import Foundation

/// One sensitive range in a text.
///
/// Ranges refer to the original text.
public struct DetectedSpan: Sendable, Equatable {
  /// Which layer produced the span.
  public enum Source: String, Sendable {
    /// A built-in pattern matched the text.
    case deterministic
    /// The on-device model matched the text.
    case model
  }

  /// Range of the match in the original text.
  public let range: Range<String.Index>
  /// Kind of sensitive value.
  public let label: RedactionLabel
  /// Layer that produced the span.
  public let source: Source

  /// Creates a span for one match in the original text.
  public init(range: Range<String.Index>, label: RedactionLabel, source: Source) {
    self.range = range
    self.label = label
    self.source = source
  }
}
