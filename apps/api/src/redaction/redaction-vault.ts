import type { DetectedSpan, RedactionLabel } from "./redaction.types.js";

/**
 * Per-request reversible map. Never persist, log or send it to a model.
 * Tokens are stable per distinct value and typed: {{p1:email}}.
 */
export class RedactionVault {
  private readonly tokenByValue = new Map<string, string>();
  private readonly valueByToken = new Map<string, string>();
  private counter = 0;

  token(value: string, label: RedactionLabel): string {
    const existing = this.tokenByValue.get(value);
    if (existing) return existing;
    this.counter += 1;
    const token = `{{p${this.counter}:${label}}}`;
    this.tokenByValue.set(value, token);
    this.valueByToken.set(token, value);
    return token;
  }

  /** Unknown tokens are left untouched: never guess a value from another request. */
  restore(text: string): string {
    let result = text;
    for (const [token, value] of this.valueByToken) {
      result = result.split(token).join(value);
    }
    return result;
  }

  apply(spans: DetectedSpan[], text: string): string {
    const sorted = [...spans].sort((a, b) => a.start - b.start);
    let result = "";
    let cursor = 0;
    for (const span of sorted) {
      if (span.start < cursor || span.end > text.length) continue;
      result += text.slice(cursor, span.start);
      result += this.token(text.slice(span.start, span.end), span.label);
      cursor = span.end;
    }
    return result + text.slice(cursor);
  }

  get size(): number {
    return this.valueByToken.size;
  }
}
