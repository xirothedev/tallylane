import type {
  CloudAutomationInput,
  CloudAutomationPreview,
  CloudAutomationProvider,
  CloudAutomationReply,
} from "@tallylane/contracts";

export const SYNTHETIC_AUTOMATION_MODEL = Symbol("synthetic-automation-model");

export type AutomationUsage = {
  inputTokens: number;
  outputTokens: number;
};

export type AutomationStreamChunk =
  | { type: "partial"; reply: CloudAutomationPreview }
  | { type: "final"; reply: CloudAutomationReply; usage?: AutomationUsage };

export type SyntheticAutomationModel = {
  disclosure: CloudAutomationProvider;
  timeoutMs?: number;
  stream(input: CloudAutomationInput, signal: AbortSignal): AsyncIterable<AutomationStreamChunk>;
};

export class AutomationLLMReplyError extends Error {
  constructor(readonly kind: "truncated" | "malformed" | "unsafe-output") {
    super("Invalid Automation LLM response");
  }
}
