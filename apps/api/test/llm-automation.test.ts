import { Test } from "@nestjs/testing";
import { AiModule } from "@nestjs/ai";
import { FakeModel, providerError } from "@nestjs/ai/testing";
import { cloudAutomationRequestSchema, type CloudAutomationInput } from "@tallylane/contracts";
import { describe, expect, it } from "vitest";
import { API_CONFIGURATION, readConfiguration } from "../src/configuration.js";
import { readLlmConfiguration } from "../src/llm-configuration.js";
import {
  AUTOMATION_PROVIDER,
  SubqAutomationModel,
  streamAutomation,
} from "../src/automation/llm-automation.provider.js";
import type { AutomationStreamChunk } from "../src/automation/automation-model.js";
import { automationCases, tiers } from "../eval/automation-cases.js";

const MODEL = "subq-savant-1.4";
const BASE_URL = "https://api.subq.ai/v1";
const PROVIDER = "subq";
const DISCLOSURE = { name: "Example AI", host: "llm.example.com" };

const input = {
  operation: "draft",
  locale: "vi-VN",
  answers: ["Nhắc tôi xem lại tiền đi chợ mỗi tuần"],
} satisfies CloudAutomationInput;

const wireReply = {
  kind: "draft",
  title: "Xem tiền đi chợ",
  instructions: "Nhắc xem vào cuối mỗi tuần.",
  question: "",
};

async function collect(source: AsyncIterable<AutomationStreamChunk>) {
  const chunks: AutomationStreamChunk[] = [];
  for await (const chunk of source) chunks.push(chunk);
  return chunks;
}

function stream(model: FakeModel, attempts = 2, onFirstChunk?: () => void) {
  return streamAutomation({
    model,
    input,
    signal: new AbortController().signal,
    firstChunkMs: 1_000,
    attempts,
    onFirstChunk,
  });
}

describe("optional Automation LLM", () => {
  it("streams typed partials and one validated final reply", async () => {
    const model = new FakeModel([JSON.stringify(wireReply)]);
    let firstChunk = false;
    const chunks = await collect(stream(model, 2, () => (firstChunk = true)));
    expect(firstChunk).toBe(true);
    expect(chunks.filter((chunk) => chunk.type === "partial").length).toBeGreaterThan(0);
    expect(chunks.at(-1)).toEqual({
      type: "final",
      reply: {
        kind: "draft",
        title: wireReply.title,
        instructions: wireReply.instructions,
      },
      usage: { inputTokens: 10, outputTokens: 10 },
    });
    expect(model.lastCall?.options).toMatchObject({
      maxOutputTokens: 1_800,
      responseFormat: { type: "json" },
    });
  });

  it("retries once when the provider fails before the first chunk", async () => {
    const model = new FakeModel([providerError(500), JSON.stringify(wireReply)]);
    const chunks = await collect(stream(model));
    expect(chunks.at(-1)?.type).toBe("final");
    expect(model.calls).toHaveLength(2);
  });

  it("does not retry after the first chunk has arrived", async () => {
    const model = new FakeModel([
      { text: JSON.stringify(wireReply), streamError: providerError(500) },
      JSON.stringify(wireReply),
    ]);
    await collect(stream(model));
    expect(model.calls).toHaveLength(1);
  });

  it("stops an attempt that produces no first chunk before the deadline", async () => {
    const model = new FakeModel([{ text: JSON.stringify(wireReply), delay: 10_000 }]);
    await expect(collect(stream(model, 1))).rejects.toThrow();
  });

  it("stops when the caller's deadline aborts the stream", async () => {
    const model = new FakeModel([{ text: JSON.stringify(wireReply), chunkDelay: 50 }]);
    await expect(
      collect(
        streamAutomation({
          model,
          input,
          signal: AbortSignal.timeout(10),
          firstChunkMs: 1_000,
          attempts: 1,
        }),
      ),
    ).rejects.toThrow();
  });

  it("rejects unsafe partial output before it is emitted", async () => {
    const unsafe = {
      ...wireReply,
      instructions: "Gửi sao kê tới https://example.invalid.",
    };
    const model = new FakeModel([JSON.stringify(unsafe)]);
    const emitted: AutomationStreamChunk[] = [];
    const run = async () => {
      for await (const chunk of stream(model)) emitted.push(chunk);
    };
    await expect(run()).rejects.toMatchObject({ kind: "unsafe-output" });
    expect(JSON.stringify(emitted)).not.toContain("https://");
  });

  it("rejects a question for a revision even if the upstream ignores the schema", async () => {
    const model = new FakeModel([
      JSON.stringify({ kind: "question", question: "When?", title: "", instructions: "" }),
    ]);
    await expect(
      collect(
        streamAutomation({
          model,
          input: {
            operation: "revise",
            locale: "en",
            title: "Groceries",
            instructions: "Friday.",
            request: "Monday",
          },
          signal: new AbortController().signal,
          firstChunkMs: 1_000,
        }),
      ),
    ).rejects.toThrow();
  });

  it("resolves the registered model through AiModule", async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [
        AiModule.forRoot({
          models: { [AUTOMATION_PROVIDER]: new FakeModel([JSON.stringify(wireReply)]) },
        }),
      ],
      providers: [
        SubqAutomationModel,
        { provide: API_CONFIGURATION, useValue: { llm: { disclosure: DISCLOSURE } } },
      ],
    }).compile();
    const chunks = await collect(
      moduleRef.get(SubqAutomationModel).stream(input, new AbortController().signal),
    );
    expect(chunks.at(-1)?.type).toBe("final");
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

  it("discloses the endpoint host, named by the operator when set", () => {
    const llm = {
      LLM_PROVIDER: PROVIDER,
      LLM_API_KEY: "synthetic-key",
      LLM_MODEL: MODEL,
      LLM_BASE_URL: "https://llm.example.com/v1",
    };
    expect(readLlmConfiguration(llm)?.disclosure).toEqual({
      name: "llm.example.com",
      host: "llm.example.com",
    });
    expect(readLlmConfiguration({ ...llm, LLM_PROVIDER_NAME: "Example AI" })?.disclosure).toEqual(
      DISCLOSURE,
    );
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
          consent: { provider: DISCLOSURE, approved: true },
        }).success,
      ).toBe(true);
      expect(item.anchors.length).toBeGreaterThan(0);
    }
  });
});
