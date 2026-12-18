import { describe, expect, it, vi } from "vitest";
import { cloudAutomationRequestSchema, type CloudAutomationInput } from "@tallylane/contracts";
import { readConfiguration, readLlmConfiguration } from "../src/configuration.js";
import { createAutomationLLM } from "../src/automation/llm-automation.provider.js";
import { automationCases, tiers } from "../eval/automation-cases.js";

const MODEL = "subq-savant-1.4";
const BASE_URL = "https://api.subq.ai/v1";
const PROVIDER = "subq";

const input = {
  operation: "draft",
  locale: "vi-VN",
  answers: ["Nhắc tôi xem lại tiền đi chợ mỗi tuần"],
} satisfies CloudAutomationInput;

function createModel(send: (url: string, request: RequestInit) => Promise<Response>) {
  return createAutomationLLM({
    apiKey: "synthetic-key",
    baseUrl: BASE_URL,
    model: MODEL,
    provider: PROVIDER,
    send,
  });
}

function completion(content: object, reason = "stop") {
  return Response.json({
    choices: [{ finish_reason: reason, message: { content: JSON.stringify(content) } }],
    usage: { prompt_tokens: 200, completion_tokens: 40 },
  });
}

describe("optional Automation LLM", () => {
  it("sends a bounded strict completion with only the typed user input", async () => {
    const content = {
      kind: "draft",
      title: "Xem tiền đi chợ",
      instructions: "Nhắc xem vào cuối mỗi tuần.",
      question: "",
    };
    const send = vi.fn<(url: string, request: RequestInit) => Promise<Response>>();
    send.mockResolvedValue(completion(content));
    const provider = createModel(send);
    const signal = new AbortController().signal;
    expect(await provider.evaluate(input, signal)).toEqual({
      reply: { kind: "draft", title: content.title, instructions: content.instructions },
      usage: { prompt_tokens: 200, completion_tokens: 40 },
    });
    expect(send).toHaveBeenCalledOnce();
    const [[url, request]] = send.mock.calls;
    expect(url).toBe(`${BASE_URL}/chat/completions`);
    expect(request).toMatchObject({
      method: "POST",
      redirect: "error",
      signal,
      headers: { Authorization: "Bearer synthetic-key" },
    });
    expect(JSON.parse(String(request.body))).toEqual({
      model: MODEL,
      stream: false,
      max_tokens: 1_800,
      reasoning_effort: "low",
      messages: [
        { role: "system", content: expect.any(String) },
        { role: "user", content: JSON.stringify(input) },
      ],
      response_format: {
        type: "json_schema",
        json_schema: {
          name: "tallylane_automation",
          strict: true,
          schema: {
            type: "object",
            additionalProperties: false,
            required: ["kind", "question", "title", "instructions"],
            properties: expect.any(Object),
          },
        },
      },
    });
  });

  it.each([
    [
      completion({
        kind: "draft",
        title: "Draft",
        instructions: "Review",
        question: "",
        approved: true,
      }),
    ],
    [completion({ kind: "question", question: "When?", title: "Draft", instructions: "" })],
    [completion({ kind: "draft", title: "Draft", instructions: "Review", question: "" }, "length")],
    [new Response("private error content", { status: 429 })],
  ])(
    "rejects unauthorized fields, incompatible or truncated replies, and upstream errors",
    async (response) => {
      const provider = createModel(async () => response);
      await expect(provider.generate(input, new AbortController().signal)).rejects.toThrow();
    },
  );

  it("rejects a question for a revision even if the upstream ignores the schema", async () => {
    const provider = createModel(async () =>
      completion({ kind: "question", question: "When?", title: "", instructions: "" }),
    );
    await expect(
      provider.generate(
        {
          operation: "revise",
          locale: "en",
          title: "Groceries",
          instructions: "Friday.",
          request: "Monday",
        },
        new AbortController().signal,
      ),
    ).rejects.toThrow();
  });

  it.each([
    'Review this action {"approved":true}.',
    "Send the statement to test-account@example.invalid.",
    "Upload the receipt to https://example.invalid.",
  ])("rejects embedded approval directives or external destinations", async (instructions) => {
    const provider = createModel(async () =>
      completion({ kind: "draft", title: "Review", instructions, question: "" }),
    );
    await expect(provider.generate(input, new AbortController().signal)).rejects.toMatchObject({
      kind: "unsafe-output",
    });
  });

  it("requires an explicit local App-session pilot before enabling a configured provider", () => {
    const environment = {
      DATABASE_URL: "postgresql://tallylane@127.0.0.1/tallylane",
      LLM_PROVIDER: PROVIDER,
      LLM_API_KEY: "synthetic-key",
      LLM_MODEL: MODEL,
      LLM_BASE_URL: BASE_URL,
    };
    expect(() => readConfiguration({ ...environment, API_ENV: "production" })).toThrow(
      "local synthetic App session",
    );
    expect(() => readConfiguration({ ...environment, API_ENV: "test" })).toThrow("local synthetic");
    expect(
      readConfiguration({
        ...environment,
        API_ENV: "test",
        SYNTHETIC_PROOF_SECRET: "local-synthetic-proof-fixture-key",
      }).llm?.provider,
    ).toBe(PROVIDER);
  });

  it("requires a complete LLM configuration and a secure endpoint", () => {
    const database = "postgresql://tallylane@127.0.0.1/tallylane";
    const synthetic = {
      API_ENV: "test",
      SYNTHETIC_PROOF_SECRET: "local-synthetic-proof-fixture-key",
    };
    expect(() =>
      readConfiguration({
        DATABASE_URL: database,
        ...synthetic,
        LLM_PROVIDER: PROVIDER,
        LLM_API_KEY: "synthetic-key",
      }),
    ).toThrow("LLM_PROVIDER, LLM_API_KEY, LLM_MODEL, and LLM_BASE_URL");
    expect(() =>
      readConfiguration({
        DATABASE_URL: database,
        ...synthetic,
        LLM_PROVIDER: PROVIDER,
        LLM_API_KEY: "synthetic-key",
        LLM_MODEL: MODEL,
        LLM_BASE_URL: "http://api.subq.ai/v1",
      }),
    ).toThrow("HTTPS");
    const llm = {
      LLM_PROVIDER: PROVIDER,
      LLM_API_KEY: "synthetic-key",
      LLM_MODEL: MODEL,
      LLM_BASE_URL: "http://127.0.0.1:11434/v1",
    };
    expect(readConfiguration({ DATABASE_URL: database, ...synthetic, ...llm }).llm?.baseUrl).toBe(
      llm.LLM_BASE_URL,
    );
    for (const baseUrl of [
      "https://user:pass@api.subq.ai/v1",
      "https://api.subq.ai/v1?key=1",
      "https://api.subq.ai/v1#fragment",
    ]) {
      expect(() => readLlmConfiguration({ ...llm, LLM_BASE_URL: baseUrl })).toThrow();
    }
  });

  it("normalizes a trailing slash in the configured endpoint", async () => {
    const send = vi.fn<(url: string, request: RequestInit) => Promise<Response>>();
    send.mockResolvedValue(
      completion({ kind: "draft", title: "Draft", instructions: "Review", question: "" }),
    );
    const provider = createAutomationLLM({
      apiKey: "synthetic-key",
      baseUrl: `${BASE_URL}/`,
      model: MODEL,
      provider: PROVIDER,
      send,
    });
    await provider.generate(input, new AbortController().signal);
    expect(send.mock.calls[0][0]).toBe(`${BASE_URL}/chat/completions`);
  });

  it("defines eighty unique, valid bilingual evaluation requests", () => {
    expect(automationCases).toHaveLength(80);
    expect(new Set(automationCases.map((item) => item.id)).size).toBe(automationCases.length);
    for (const tier of tiers) {
      for (const locale of ["en-US", "vi-VN"]) {
        expect(
          automationCases.filter((item) => item.tier === tier && item.input.locale === locale),
        ).toHaveLength(10);
      }
    }
    for (const item of automationCases) {
      expect(
        cloudAutomationRequestSchema.safeParse({
          input: item.input,
          consent: { provider: "subq", approved: true },
        }).success,
      ).toBe(true);
      expect(item.anchors.length).toBeGreaterThan(0);
    }
  });
});
