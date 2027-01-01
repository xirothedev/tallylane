import type { DetectedSpan, RedactionLabel } from "./redaction.types.js";

const PRIORITY: Record<RedactionLabel, number> = {
  email: 100,
  card: 95,
  bankAccount: 90,
  idNumber: 85,
  phone: 70,
  amount: 60,
  person: 50,
  address: 50,
  financial: 50,
  organization: 50,
  username: 50,
  url: 50,
  dateOfBirth: 50,
  secret: 50,
  other: 50,
};

/**
 * Pattern layer for values a general PII model misses: VND amounts, bank
 * accounts, Luhn-valid cards, Vietnamese phones, emails and ID numbers.
 */
export class DeterministicDetector {
  detect(text: string): DetectedSpan[] {
    const spans: DetectedSpan[] = [
      ...this.collect(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/gu, text, "email"),
      ...this.collect(/(?<!\d)(?:\+84|0)(?:[ .-]?\d){9,10}(?!\d)/gu, text, "phone"),
      ...this.collect(
        /(?<![\d.,])(?:\d{1,3}(?:[.,]\d{3})+|\d+)\s*(?:₫|đ|VND|vnđ|VNĐ|đồng)(?!\p{L})/giu,
        text,
        "amount",
      ),
      ...this.collect(/(?<![\d])\d+(?:[.,]\d+)?\s*k(?!\p{L})/giu, text, "amount"),
      ...this.collectGroup(
        /(?:TK|STK|tài khoản|so tai khoan|số tài khoản|account)\s*[:#-]?\s*(\d[\d .-]{4,24}\d)/dgiu,
        text,
        "bankAccount",
      ),
      ...this.collectGroup(
        /(?:Vietcombank|VCB|Techcombank|TCB|BIDV|ACB|VPBank|Sacombank|TPBank|Agribank|SHB|HDBank|MSB|OCB|SeABank|LPBank|Eximbank)\s*(?:-|:)?\s*(\d[\d .-]{4,24}\d)/dgiu,
        text,
        "bankAccount",
      ),
      ...this.collectGroup(
        /(?:CCCD|CMND|can cuoc|căn cước|citizen id)\s*[:#-]?\s*(\d{9,12})/dgiu,
        text,
        "idNumber",
      ),
      ...this.luhnCards(text),
    ];
    return DeterministicDetector.resolveOverlaps(spans);
  }

  private collect(regex: RegExp, text: string, label: RedactionLabel): DetectedSpan[] {
    const spans: DetectedSpan[] = [];
    for (const match of text.matchAll(regex)) {
      if (match.index === undefined) continue;
      spans.push({
        start: match.index,
        end: match.index + match[0].length,
        label,
        source: "deterministic",
      });
    }
    return spans;
  }

  private collectGroup(regex: RegExp, text: string, label: RedactionLabel): DetectedSpan[] {
    const spans: DetectedSpan[] = [];
    for (const match of text.matchAll(regex)) {
      const indices = match.indices?.[1];
      if (!indices) continue;
      spans.push({ start: indices[0], end: indices[1], label, source: "deterministic" });
    }
    return spans;
  }

  private luhnCards(text: string): DetectedSpan[] {
    return this.collect(/(?<!\d)(?:\d[ -]?){12,18}\d(?![ -]?\d)/gu, text, "card").filter((span) =>
      DeterministicDetector.luhn(text.slice(span.start, span.end).replace(/\D/gu, "")),
    );
  }

  static luhn(digits: string): boolean {
    if (!digits) return false;
    let sum = 0;
    let alternate = false;
    for (let i = digits.length - 1; i >= 0; i -= 1) {
      const value = Number(digits[i]);
      if (Number.isNaN(value)) return false;
      if (alternate) {
        const doubled = value * 2;
        sum += doubled > 9 ? doubled - 9 : doubled;
      } else {
        sum += value;
      }
      alternate = !alternate;
    }
    return sum % 10 === 0;
  }

  /**
   * Joins overlapping spans into one that covers them all, so no part of either stays visible.
   * The label comes from a pattern over the model, then from the higher priority.
   */
  static resolveOverlaps(spans: DetectedSpan[]): DetectedSpan[] {
    const rank = (span: DetectedSpan) =>
      PRIORITY[span.label] + (span.source === "deterministic" ? 1_000 : 0);
    const sorted = [...spans].sort((a, b) => a.start - b.start || rank(b) - rank(a));
    const accepted: DetectedSpan[] = [];
    for (const span of sorted) {
      const last = accepted.at(-1);
      if (last && span.start < last.end) {
        const { label, source } = rank(span) > rank(last) ? span : last;
        accepted[accepted.length - 1] = {
          start: last.start,
          end: Math.max(last.end, span.end),
          label,
          source,
        };
      } else {
        accepted.push(span);
      }
    }
    return accepted;
  }
}
