import { describe, expect, it } from "vitest";
import { DeterministicDetector } from "../src/redaction/deterministic-detector.js";

const detector = new DeterministicDetector();
const values = (text: string) =>
  detector.detect(text).map((span) => [span.label, text.slice(span.start, span.end)] as const);

describe("DeterministicDetector", () => {
  it("finds bank SMS amounts and accounts", () => {
    const found = values("TK 1234567890 tai VCB bi tru 250,000 VND luc 08/12/2026.");
    expect(found).toContainEqual(["bankAccount", "1234567890"]);
    expect(found.some(([label, value]) => label === "amount" && value.includes("250,000"))).toBe(
      true,
    );
  });

  it("matches VND amounts but not dates", () => {
    expect(values("Chuyển 15.000.000 VND")).toContainEqual(["amount", "15.000.000 VND"]);
    expect(values("Giá 80.000đ").some(([label]) => label === "amount")).toBe(true);
    expect(values("Còn 500k").some(([label]) => label === "amount")).toBe(true);
    expect(values("Ngày 08/12/2026").some(([label]) => label === "amount")).toBe(false);
  });

  it("requires Luhn for cards", () => {
    expect(values("Thẻ 4111 1111 1111 1111").some(([label]) => label === "card")).toBe(true);
    expect(values("Thẻ 4111 1111 1111 1112").some(([label]) => label === "card")).toBe(false);
  });

  it("finds Vietnamese phones and emails", () => {
    const found = values("Gọi 0912 345 678 hoặc mail an.nguyen@example.com");
    expect(found).toContainEqual(["phone", "0912 345 678"]);
    expect(found).toContainEqual(["email", "an.nguyen@example.com"]);
  });

  it("knows Luhn values", () => {
    expect(DeterministicDetector.luhn("4111111111111111")).toBe(true);
    expect(DeterministicDetector.luhn("4111111111111112")).toBe(false);
    expect(DeterministicDetector.luhn("")).toBe(false);
  });
});
