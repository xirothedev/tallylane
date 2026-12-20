import Foundation

/// Pattern-based layer for values a general PII model does not cover reliably: money amounts, bank
/// accounts, cards, Vietnamese phones and emails.
///
/// It never replaces the model layer; it complements it.
public struct DeterministicDetector: Sendable {
  /// Creates a detector that uses only the built-in patterns.
  public init() {}

  /// Returns non-overlapping spans for amounts, accounts, cards, phones, and emails.
  public func detect(in text: String) -> [DetectedSpan] {
    var spans: [DetectedSpan] = []
    spans += capture(
      pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, label: .email, in: text)
    spans += capture(
      pattern: #"(?<![\d])(?:\+84|0)(?:[ .-]?\d){9,10}(?![\d])"#, label: .phone, in: text)
    spans += capture(
      pattern: #"(?<![\d.,])(?:\d{1,3}(?:[.,]\d{3})+|\d+)\s*(?:₫|đ|VND|vnđ|VNĐ|đồng)(?![\p{L}])"#,
      label: .amount, in: text, options: [.caseInsensitive])
    spans += capture(pattern: #"(?<![\d])\d+(?:[.,]\d+)?\s*k(?![\p{L}])"#, label: .amount, in: text)
    spans += captureGroup(
      pattern:
        #"(?i)(?:TK|STK|tài khoản|so tai khoan|số tài khoản|account)\s*[:#-]?\s*(\d[\d "#
        + #".-]{4,24}\d)"#,
      label: .bankAccount, in: text)
    spans += captureGroup(
      pattern:
        #"(?i)(?:Vietcombank|VCB|Techcombank|TCB|BIDV|ACB|VPBank|Sacombank|TPBank|Agribank|SH"#
        + #"B|HDBank|MSB|OCB|SeABank|LPBank|Eximbank)\s*(?:-|:)?\s*(\d[\d .-]{4,24}\d)"#,
      label: .bankAccount, in: text)
    spans += luhnCardSpans(in: text)
    spans += captureGroup(
      pattern: #"(?i)(?:CCCD|CMND|can cuoc|căn cước|citizen id)\s*[:#-]?\s*(\d{9,12})"#,
      label: .idNumber, in: text)
    return Self.resolveOverlaps(spans)
  }

  // MARK: - Matching

  private func capture(
    pattern: String, label: RedactionLabel, in text: String,
    options: NSRegularExpression.Options = []
  ) -> [DetectedSpan] {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
      return []
    }
    let full = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: full).compactMap { match -> DetectedSpan? in
      guard let range = Range(match.range, in: text) else { return nil }
      return DetectedSpan(range: range, label: label, source: .deterministic)
    }
  }

  private func captureGroup(
    pattern: String, group: Int = 1, label: RedactionLabel, in text: String,
    options: NSRegularExpression.Options = []
  ) -> [DetectedSpan] {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
      return []
    }
    let full = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: full).compactMap { match -> DetectedSpan? in
      guard let range = Range(match.range(at: group), in: text) else { return nil }
      return DetectedSpan(range: range, label: label, source: .deterministic)
    }
  }

  private func luhnCardSpans(in text: String) -> [DetectedSpan] {
    guard
      let regex = try? NSRegularExpression(pattern: #"(?<![\d])(?:\d[ -]?){12,18}\d(?![ -]?\d)"#)
    else { return [] }
    let full = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: full).compactMap { match -> DetectedSpan? in
      guard let range = Range(match.range, in: text) else { return nil }
      let digits = text[range].filter { $0.isNumber }
      guard Self.luhn(String(digits)) else { return nil }
      return DetectedSpan(range: range, label: .card, source: .deterministic)
    }
  }

  static func luhn(_ digits: String) -> Bool {
    var sum = 0
    var alternate = false
    for character in digits.reversed() {
      guard let value = character.wholeNumberValue else { return false }
      if alternate {
        let doubled = value * 2
        sum += doubled > 9 ? doubled - 9 : doubled
      } else {
        sum += value
      }
      alternate.toggle()
    }
    return !digits.isEmpty && sum.isMultiple(of: 10)
  }

  // MARK: - Overlap resolution

  private static func priority(_ label: RedactionLabel) -> Int {
    switch label {
    case .email: 100
    case .card: 95
    case .bankAccount: 90
    case .idNumber: 85
    case .phone: 70
    case .amount: 60
    default: 50
    }
  }

  static func resolveOverlaps(_ spans: [DetectedSpan]) -> [DetectedSpan] {
    let sorted = spans.sorted {
      if $0.range.lowerBound != $1.range.lowerBound {
        return $0.range.lowerBound < $1.range.lowerBound
      }
      return priority($0.label) > priority($1.label)
    }
    var accepted: [DetectedSpan] = []
    for span in sorted {
      if let last = accepted.last, span.range.lowerBound < last.range.upperBound {
        if priority(span.label) > priority(last.label) { accepted[accepted.count - 1] = span }
      } else {
        accepted.append(span)
      }
    }
    return accepted
  }
}
