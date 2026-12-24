import Foundation

/// Parses a bank balance-change notification into fields that remain subject to review.
///
/// Only shapes observed in real samples are accepted; anything else is rejected.
enum NotificationInput {
  enum Source: String, CaseIterable {
    case mbBank = "mb"
    case tcb
    case ocb
    case tpb
    case other
  }

  enum ParseError: Error, Equatable {
    case sensitiveCode
    case unrecognized
    case malformedAmount
    case malformedBalance
  }

  /// Duplicates can arrive seconds apart.
  ///
  /// The key uses the time printed in the message when there is one. Without it the delivery minute
  /// is a bucket, so two deliveries that straddle a minute boundary get different keys and a
  /// windowed match is still needed.
  struct DedupeKey: Hashable {
    let source: Source
    let normalizedBody: String
    let time: TimeKey
  }

  /// What the time part of a dedupe key is.
  enum TimeKey: Hashable {
    /// The time printed in the message, with a year only when it printed one.
    case printed(year: Int?, month: Int, day: Int, hour: Int, minute: Int)
    /// The delivery minute, used only when the message printed no time.
    case receivedMinute(Int)
  }

  static func parse(_ text: String, source: Source, currencyCode: String = "VND") throws -> Draft {
    try parse(title: "", body: text, source: source, currencyCode: currencyCode)
  }

  /// Some banks put the amount in the title, so the title is part of the input.
  static func parse(
    title: String = "", subtitle: String? = nil, body: String, source: Source,
    currencyCode: String = "VND"
  ) throws -> Draft {
    guard !containsSensitiveCode([title, subtitle ?? "", body].joined(separator: " ")) else {
      throw ParseError.sensitiveCode
    }
    switch source {
    case .mbBank: return try parseMB(body, currencyCode: currencyCode)
    case .tcb: return try parseTCB(title: title, body: body, currencyCode: currencyCode)
    case .ocb: return try parseOCB(body, currencyCode: currencyCode)
    case .tpb: return try parseTPB(body, currencyCode: currencyCode)
    case .other: return try parseGeneric(body, currencyCode: currencyCode)
    }
  }

  static func dedupeKey(_ text: String, source: Source, receivedAt: Date) -> DedupeKey {
    let normalized = normalize(text)
    let time: TimeKey
    if let printed = dateComponents(in: normalized) {
      time = .printed(
        year: printed.year, month: printed.month ?? 0, day: printed.day ?? 0,
        hour: printed.hour ?? 0, minute: printed.minute ?? 0)
    } else {
      time = .receivedMinute(Int((receivedAt.timeIntervalSince1970 / 60).rounded(.down)))
    }
    return DedupeKey(source: source, normalizedBody: normalized, time: time)
  }

  static func normalize(_ text: String) -> String {
    text.precomposedStringWithCanonicalMapping
      .split(whereSeparator: { $0.isWhitespace })
      .joined(separator: " ")
  }

  /// Bank apps push one-time codes and passwords through the same channel as balance changes.
  ///
  /// A deny-list is a heuristic, not a guarantee, but a match is never recorded.
  static func containsSensitiveCode(_ text: String) -> Bool {
    // Fold so that a mixed spelling such as "Mã xac thuc" is still recognized.
    let folded = text.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
    if folded.range(of: #"\botp\b"#, options: .regularExpression) != nil { return true }
    return sensitiveMarkers.contains { folded.contains($0) }
  }

  // "otp" is checked with word boundaries separately, so "Hotpot" is not a code.
  private static let sensitiveMarkers = [
    "mã xác thực", "ma xac thuc", "mã xác nhận", "ma xac nhan", "mã xác minh",
    "ma xac minh", "mã kích hoạt", "ma kich hoat", "mã bảo mật", "ma bao mat", "mã đăng nhập",
    "ma dang nhap", "mật khẩu", "mat khau", "mật mã", "mat ma", "nhập mã", "nhap ma",
    "verification code", "one-time", "passcode", "password",
  ]

  /// Reads the first printed date and time: DD/MM/YY HH:mm, DD/MM HH:mm, or DD/MM/YY;HH:mm.
  ///
  /// A year is absent from some banks. It has no time zone, so it is not a Date.
  static func dateComponents(in text: String) -> DateComponents? {
    guard
      let match = text.firstMatch(
        of: /(\d{2})\/(\d{2})(?:\/(\d{2}))?[ ;](\d{2}):(\d{2})/),
      let day = Int(match.1), let month = Int(match.2),
      let hour = Int(match.4), let minute = Int(match.5)
    else { return nil }
    guard (1...31).contains(day), (1...12).contains(month), (0...23).contains(hour),
      (0...59).contains(minute)
    else { return nil }
    let year = match.3.flatMap { Int($0) }.map { 2000 + $0 }
    return DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
  }

  /// Removes a currency word or symbol before parsing a magnitude.
  static func stripCurrency(_ text: String) -> String {
    text.replacingOccurrences(of: "VND", with: "", options: .caseInsensitive)
      .replacingOccurrences(of: "₫", with: "")
      .trimmingCharacters(in: .whitespaces)
  }

  /// Parses a signed magnitude such as "+2,000 VND" or "-2000VND".
  static func signedAmount(
    _ text: String, currencyCode: String, locale: AmountInput.Locale
  ) throws -> (Spending.Direction, Money) {
    var value = text.trimmingCharacters(in: .whitespaces)
    value = value.replacingOccurrences(of: "−", with: "-")
      .replacingOccurrences(of: "–", with: "-")
    let direction: Spending.Direction
    if value.hasPrefix("+") {
      direction = .inflow
      value.removeFirst()
    } else if value.hasPrefix("-") {
      direction = .outflow
      value.removeFirst()
    } else {
      throw ParseError.malformedAmount
    }
    do {
      let amount = try AmountInput.parse(
        stripCurrency(value), currencyCode: currencyCode, locale: locale)
      return (direction, amount)
    } catch {
      throw ParseError.malformedAmount
    }
  }
}
