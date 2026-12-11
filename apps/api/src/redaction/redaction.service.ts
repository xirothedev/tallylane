import { Injectable } from "@nestjs/common";
import { DeterministicDetector } from "./deterministic-detector.js";
import { NewmeanDetector } from "./pii-detector.js";
import type { DetectedSpan } from "./redaction.types.js";
import { RedactionVault } from "./redaction-vault.js";

export interface RedactionResult {
  text: string;
  vault: RedactionVault;
  spans: DetectedSpan[];
}

/** Model + deterministic layers, replaced by reversible tokens. */
@Injectable()
export class RedactionService {
  constructor(
    private readonly detector: NewmeanDetector,
    private readonly deterministic: DeterministicDetector,
  ) {}

  /**
   * Throws instead of returning unredacted text when the model layer fails.
   * Callers must not send the original text after an error.
   */
  async redact(text: string): Promise<RedactionResult> {
    const modelSpans = await this.detector.detect(text);
    const deterministicSpans = this.deterministic.detect(text);
    const merged = RedactionService.merge(deterministicSpans, modelSpans);
    const vault = new RedactionVault();
    return { text: vault.apply(merged, text), vault, spans: merged };
  }

  /** Deterministic spans win over model spans when they overlap. */
  static merge(deterministic: DetectedSpan[], model: DetectedSpan[]): DetectedSpan[] {
    const accepted = [...deterministic];
    for (const span of model) {
      if (!accepted.some((existing) => existing.start < span.end && span.start < existing.end)) {
        accepted.push(span);
      }
    }
    return accepted.sort((a, b) => a.start - b.start);
  }
}
