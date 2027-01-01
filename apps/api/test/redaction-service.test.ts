import { describe, expect, it, vi } from "vitest";
import { NewmeanDetector } from "../src/redaction/pii-detector.js";
import { DeterministicDetector } from "../src/redaction/deterministic-detector.js";
import { RedactionService } from "../src/redaction/redaction.service.js";
import type { DetectedSpan } from "../src/redaction/redaction.types.js";

const model = vi.hoisted(() => ({ createRedactor: vi.fn() }));
vi.mock("@newmean-ai/pii", () => model);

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

  it("masks all of a model span that only partly overlaps a pattern", async () => {
    const address = "12 Nguyễn Trãi, 0912 345 678, Quận 1";
    const text = `Giao tới ${address}.`;
    const start = text.indexOf(address);
    const result = await service(
      new FixedDetector([
        { start, end: start + address.length, label: "address", source: "model" },
      ]),
    ).redact(text);
    expect(result.text).toBe("Giao tới {{p1:phone}}.");
    expect(result.vault.restore(result.text)).toBe(text);
  });

  it("loads the model again after a failed load", async () => {
    model.createRedactor
      .mockRejectedValueOnce(new Error("download failed"))
      .mockResolvedValueOnce({ detect: async () => [] });
    const detector = new NewmeanDetector();
    await expect(detector.detect("An")).rejects.toThrow("download failed");
    await expect(detector.detect("An")).resolves.toEqual([]);
  });

  it("fails closed when the model layer fails", async () => {
    await expect(service(new ThrowingDetector()).redact("Chuyển 250,000 VND")).rejects.toThrow(
      "model unavailable",
    );
  });
});
