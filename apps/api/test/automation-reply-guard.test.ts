import { describe, expect, it } from "vitest";
import type { CloudAutomationPreview } from "@tallylane/contracts";
import { guardAutomationPreviews } from "../src/automation/automation-reply-guard.js";

async function* stream(values: CloudAutomationPreview[]) {
  yield* values;
}

async function collect(source: AsyncIterable<CloudAutomationPreview>) {
  const seen: CloudAutomationPreview[] = [];
  for await (const reply of source) seen.push(reply);
  return seen;
}

describe("Automation reply guard", () => {
  it("holds one partial back and releases it when the stream ends", async () => {
    const first = { kind: "draft" as const, title: "Groceries" };
    const second = { kind: "draft" as const, title: "Groceries", instructions: "Review weekly" };
    await expect(collect(guardAutomationPreviews(stream([first, second])))).resolves.toEqual([
      first,
      second,
    ]);
  });

  it("rejects a pattern completed by the next chunk before the earlier one is emitted", async () => {
    const seen: CloudAutomationPreview[] = [];
    const run = async () => {
      for await (const reply of guardAutomationPreviews(
        stream([
          { instructions: "See https://exa" },
          { instructions: "See https://example.invalid" },
        ]),
      )) {
        seen.push(reply);
      }
    };
    await expect(run()).rejects.toMatchObject({ kind: "unsafe-output" });
    expect(seen).toEqual([]);
  });

  it("emits safe chunks before rejecting an unsafe one", async () => {
    const seen: CloudAutomationPreview[] = [];
    const safe = { title: "Review" };
    const run = async () => {
      for await (const reply of guardAutomationPreviews(
        stream([safe, { title: "Review", question: "When?" }, { instructions: "Reply to a@b.co" }]),
      )) {
        seen.push(reply);
      }
    };
    await expect(run()).rejects.toMatchObject({ kind: "unsafe-output" });
    expect(seen).toEqual([safe]);
  });
});
