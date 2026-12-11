import { describe, expect, it } from "vitest";
import { DeterministicDetector } from "../src/redaction/deterministic-detector.js";
import { RedactionService } from "../src/redaction/redaction.service.js";
import type { DetectedSpan } from "../src/redaction/redaction.types.js";

class FixedDetector {
  constructor(private readonly spans: DetectedSpan[]) {}
  async detect(): Promise<DetectedSpan[]> {
    return this.spans;
  }
}

class ThrowingDetector {
  async detect(): Promise<DetectedSpan[]> {
    throw new Error("model unavailable");
  }
}

const service = (detector: { detect: () => Promise<DetectedSpan[]> }) =>
  new RedactionService(detector as never, new DeterministicDetector());

describe("RedactionService", () => {
  it("lets deterministic spans win over model overlap", async () => {
    const text = "Chuyển 250,000 VND cho An.";
    const start = text.indexOf("250,000 VND");
    const result = await service(
      new FixedDetector([
        { start, end: start + "250,000 VND".length, label: "financial", source: "model" },
      ]),
    ).redact(text);
    expect(result.text).toContain("{{p1:amount}}");
    expect(result.vault.restore(result.text)).toBe(text);
  });

  it("keeps non-overlapping model spans", async () => {
    const text = "Xin chào Nguyễn Văn An.";
    const start = text.indexOf("Nguyễn Văn An");
    const result = await service(
      new FixedDetector([
        { start, end: start + "Nguyễn Văn An".length, label: "person", source: "model" },
      ]),
    ).redact(text);
    expect(result.text).toContain("{{p1:person}}");
    expect(result.vault.restore(result.text)).toBe(text);
  });

  it("fails closed when the model layer fails", async () => {
    await expect(service(new ThrowingDetector()).redact("Chuyển 250,000 VND")).rejects.toThrow(
      "model unavailable",
    );
  });
});
