import Foundation

/// Redacted text and the vault that can restore it.
public struct RedactionResult: Sendable {
  /// Text with accepted spans replaced by tokens.
  public let text: String
  /// Vault that maps those tokens back to the original values.
  public let vault: RedactionVault
  /// Spans that were replaced.
  public let spans: [DetectedSpan]

  /// Creates a redaction result.
  public init(text: String, vault: RedactionVault, spans: [DetectedSpan]) {
    self.text = text
    self.vault = vault
    self.spans = spans
  }
}

/// Runs the model layer and the deterministic layer, then replaces every accepted span with a
/// reversible token.
public struct RedactionService: Sendable {
  private let detector: any PIIDetecting
  private let deterministic: DeterministicDetector

  /// Creates a service that runs `detector` and the deterministic patterns.
  public init(
    detector: any PIIDetecting, deterministic: DeterministicDetector = DeterministicDetector()
  ) {
    self.detector = detector
    self.deterministic = deterministic
  }

  /// Throws instead of returning unredacted text when the model layer fails.
  ///
  /// Callers must not send the original text after an error.
  public func redact(_ text: String) async throws -> RedactionResult {
    let modelSpans = try await detector.detect(text)
    let deterministicSpans = deterministic.detect(in: text)
    let merged = Self.merge(deterministic: deterministicSpans, model: modelSpans)
    let vault = RedactionVault()
    let redacted = vault.apply(spans: merged, to: text)
    return RedactionResult(text: redacted, vault: vault, spans: merged)
  }

  /// Deterministic spans win over model spans when they overlap.
  static func merge(deterministic: [DetectedSpan], model: [DetectedSpan]) -> [DetectedSpan] {
    var accepted = deterministic
    for span in model where !accepted.contains(where: { $0.range.overlaps(span.range) }) {
      accepted.append(span)
    }
    return accepted.sorted { $0.range.lowerBound < $1.range.lowerBound }
  }
}
