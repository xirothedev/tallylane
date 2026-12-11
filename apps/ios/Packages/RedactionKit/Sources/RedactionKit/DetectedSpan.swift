import Foundation

/// One sensitive range in a text. Ranges refer to the original text.
public struct DetectedSpan: Sendable, Equatable {
  public enum Source: String, Sendable {
    case deterministic
    case model
  }

  public let range: Range<String.Index>
  public let label: RedactionLabel
  public let source: Source

  public init(range: Range<String.Index>, label: RedactionLabel, source: Source) {
    self.range = range
    self.label = label
    self.source = source
  }
}
