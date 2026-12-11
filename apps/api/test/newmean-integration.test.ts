import { describe, expect, it } from "vitest";
import { NewmeanDetector } from "../src/redaction/pii-detector.js";

const run = process.env.RUN_MODEL_TESTS === "1" ? describe : describe.skip;

run("NewmeanDetector", () => {
  it("finds a Vietnamese person and email", async () => {
    const spans = await new NewmeanDetector({ size: "medium" }).detect(
      "Xin chào, tôi là Nguyễn Văn An, email an.nguyen@example.com.",
    );
    expect(spans.some((span) => span.label === "person")).toBe(true);
    expect(spans.some((span) => span.label === "email")).toBe(true);
  }, 120_000);
});
