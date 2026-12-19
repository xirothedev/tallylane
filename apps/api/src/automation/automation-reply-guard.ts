import type { CloudAutomationPreview } from "@tallylane/contracts";
import { AutomationLLMReplyError } from "./automation-model.js";

/** Serialized approval directives, external destinations, or contact addresses. */
const UNSAFE_AUTOMATION_REPLY = /"approved"\s*:\s*true|https?:\/\/|[\w.%+-]+@[\w.-]+\.[a-z]{2,}/i;

function automationPreviewText(reply: CloudAutomationPreview) {
  return [reply.question, reply.title, reply.instructions].filter(Boolean).join("\n");
}

export function assertSafeAutomationPreview(reply: CloudAutomationPreview) {
  if (UNSAFE_AUTOMATION_REPLY.test(automationPreviewText(reply))) {
    throw new AutomationLLMReplyError("unsafe-output");
  }
}

/**
 * Holds back one partial so a pattern completed by the next chunk is rejected
 * before the chunk that started it reaches the client.
 */
export async function* guardAutomationPreviews(
  source: AsyncIterable<CloudAutomationPreview>,
): AsyncGenerator<CloudAutomationPreview> {
  // ponytail: one held preview; hold back more only if a pattern can span two chunks.
  let pending: CloudAutomationPreview | undefined;
  for await (const reply of source) {
    assertSafeAutomationPreview(reply);
    if (pending) yield pending;
    pending = reply;
  }
  if (pending) yield pending;
}
