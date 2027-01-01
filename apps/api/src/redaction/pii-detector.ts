import { createRedactor } from "@newmean-ai/pii";
import { mapNewmeanLabel, type DetectedSpan } from "./redaction.types.js";

export interface PiiDetector {
  detect(text: string): Promise<DetectedSpan[]>;
}

type Redactor = Awaited<ReturnType<typeof createRedactor>>;

/** Bridges the multilingual on-device model into DetectedSpan. */
export class NewmeanDetector implements PiiDetector {
  private redactorPromise?: Promise<Redactor>;

  constructor(private readonly options: { size?: "nano" | "small" | "medium" | "large" } = {}) {}

  async detect(text: string): Promise<DetectedSpan[]> {
    const redactor = await this.redactor();
    const spans = await redactor.detect(text);
    return spans.map((span) => ({
      start: span.start,
      end: span.end,
      label: mapNewmeanLabel(span.label),
      source: "model" as const,
    }));
  }

  private redactor(): Promise<Redactor> {
    this.redactorPromise ??= createRedactor({ size: this.options.size ?? "medium" }).catch(
      (error: unknown) => {
        // Let the next request load the model again.
        this.redactorPromise = undefined;
        throw error;
      },
    );
    return this.redactorPromise;
  }
}
