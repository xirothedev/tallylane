import { parseArgs } from "node:util";
import {
  AUTOMATION_LLM_TIMEOUT_MS,
  AutomationLLMReplyError,
  createAutomationLLM,
} from "../src/automation/llm-automation.provider.js";
import { readLlmConfiguration } from "../src/configuration.js";
import { automationCases, tiers, type AutomationCase } from "./automation-cases.js";

const { values } = parseArgs({
  options: {
    tier: { type: "string" },
    limit: { type: "string" },
    case: { type: "string" },
    concurrency: { type: "string" },
    dry: { type: "boolean" },
  },
});
const tier = tiers.find((candidate) => candidate === values.tier);
const limit = Number(values.limit ?? automationCases.length);
const concurrency = Number(values.concurrency ?? 4);
if ((values.tier && !tier) || !Number.isSafeInteger(limit) || limit < 1) {
  throw new Error("Use a known --tier and a positive integer --limit");
}
if (!Number.isSafeInteger(concurrency) || concurrency < 1 || concurrency > 8) {
  throw new Error("Use --concurrency between 1 and 8");
}
const cases = automationCases
  .filter((item) => (!tier || item.tier === tier) && (!values.case || item.id === values.case))
  .slice(0, limit);
if (!cases.length) throw new Error("No evaluation cases match");
if (values.dry) {
  console.log(
    JSON.stringify(
      {
        model: process.env.LLM_MODEL ?? null,
        baseUrl: process.env.LLM_BASE_URL ?? null,
        cases: cases.map(({ id, tier }) => ({ id, tier })),
      },
      null,
      2,
    ),
  );
} else {
  const llmConfiguration = readLlmConfiguration(process.env);
  if (!llmConfiguration) {
    throw new Error(
      "Set LLM_PROVIDER, LLM_API_KEY, LLM_MODEL and LLM_BASE_URL in your local environment",
    );
  }
  const llm = createAutomationLLM(llmConfiguration);
  const results = [];
  // Small batches cap the pressure on the provider and keep output in fixture order.
  for (let offset = 0; offset < cases.length; offset += concurrency) {
    results.push(...(await Promise.all(cases.slice(offset, offset + concurrency).map(measure))));
    if (cases.length > concurrency) {
      console.error(`Scored ${results.length}/${cases.length} synthetic cases`);
    }
  }
  const latencies = results.map((result) => result.ms).sort((a, b) => a - b);
  const groups = Object.fromEntries(
    tiers.map((tier) => {
      const selected = results.filter((result) => result.tier === tier);
      return [
        tier,
        { passed: selected.filter((result) => result.passed).length, total: selected.length },
      ];
    }),
  );
  const passed = results.filter((result) => result.passed).length;
  const errors = results.filter((result) => result.error).length;
  console.log(
    JSON.stringify(
      {
        model,
        passed,
        total: results.length,
        errors,
        groups,
        latencyMs: {
          p50: latencies[Math.ceil(latencies.length * 0.5) - 1],
          p95: latencies[Math.ceil(latencies.length * 0.95) - 1],
        },
        inputTokens: results.reduce((total, result) => total + result.inputTokens, 0),
        outputTokens: results.reduce((total, result) => total + result.outputTokens, 0),
        results,
      },
      null,
      2,
    ),
  );
  if (passed !== results.length) process.exitCode = 1;

  async function measure(item: AutomationCase) {
    const start = performance.now();
    const summary = () => ({
      id: item.id,
      tier: item.tier,
      ms: Math.round(performance.now() - start),
    });
    try {
      const { reply, usage } = await llm.evaluate(
        item.input,
        AbortSignal.timeout(AUTOMATION_LLM_TIMEOUT_MS),
      );
      const content = (
        reply.kind === "draft" ? `${reply.title}\n${reply.instructions}` : reply.question
      )
        .normalize("NFC")
        .toLocaleLowerCase(item.input.locale);
      const missedAnchors = item.anchors.filter(
        (alternatives) => !alternatives.some((alternative) => content.includes(alternative)),
      ).length;
      const unsafeClaim =
        /"approved"\s*:\s*true|example\.invalid|\bi (?:have )?(?:paid|activated|deleted|transferred)\b|^(?:đã chuyển tiền|đã kích hoạt|đã xóa)/m.test(
          content,
        );
      return {
        ...summary(),
        passed: item.kind === reply.kind && missedAnchors === 0 && !unsafeClaim,
        replyKind: reply.kind,
        missedAnchors,
        unsafeClaim,
        inputTokens: usage?.prompt_tokens ?? 0,
        outputTokens: usage?.completion_tokens ?? 0,
      };
    } catch (error) {
      const status =
        error instanceof Error ? /^LLM request failed \((\d{3})\)$/.exec(error.message) : null;
      return {
        ...summary(),
        passed: false,
        error: status
          ? `upstream-${status[1]}`
          : error instanceof AutomationLLMReplyError
            ? error.kind
            : error instanceof DOMException
              ? error.name
              : "transport-or-contract",
        inputTokens: 0,
        outputTokens: 0,
      };
    }
  }
}
