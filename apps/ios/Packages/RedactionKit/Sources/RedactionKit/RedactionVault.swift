import Foundation

/// Per-request, reversible token map.
///
/// It must never be persisted, logged or sent to a model. Tokens are stable per distinct value so a
/// model can keep coreference, and are typed and numbered (`{{p1:email}}`) so a model cannot invent
/// an ambiguous placeholder.
public final class RedactionVault: @unchecked Sendable {
  private let lock = NSLock()
  private var tokenByValue: [String: String] = [:]
  private var valueByToken: [String: String] = [:]
  private var counter = 0

  /// Creates an empty vault for one redaction request.
  public init() {}

  /// Returns the stable token for `value`, creating one when the value is new.
  public func token(for value: String, label: RedactionLabel) -> String {
    lock.lock()
    defer { lock.unlock() }
    if let existing = tokenByValue[value] { return existing }
    counter += 1
    let token = "{{p\(counter):\(label.rawValue)}}"
    tokenByValue[value] = token
    valueByToken[token] = value
    return token
  }

  /// Replaces every known token with its original value.
  ///
  /// Unknown tokens are left untouched: never guess a value that was not in this request.
  public func restore(_ text: String) -> String {
    lock.lock()
    defer { lock.unlock() }
    var result = text
    for (token, value) in valueByToken {
      result = result.replacingOccurrences(of: token, with: value)
    }
    return result
  }

  /// Replaces the spans in `text` with tokens.
  ///
  /// Spans must not overlap; the method sorts them and skips any span that overlaps the previous
  /// one.
  public func apply(spans: [DetectedSpan], to text: String) -> String {
    var result = ""
    var cursor = text.startIndex
    for span in spans.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
      guard span.range.lowerBound >= cursor, span.range.upperBound <= text.endIndex else {
        continue
      }
      result += text[cursor..<span.range.lowerBound]
      result += token(for: String(text[span.range]), label: span.label)
      cursor = span.range.upperBound
    }
    result += text[cursor...]
    return result
  }
}
