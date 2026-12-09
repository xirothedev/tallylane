import Foundation

/// Parses a bank balance-change notification into fields that remain subject to review.
/// Only shapes observed in real samples are accepted; anything else is rejected.
enum NotificationInput {
  enum Source: String, CaseIterable {
    case mb
    case tcb
    case ocb
    case tpb
  }

  enum ParseError: Error, Equatable {
    case sensitiveCode
    case unrecognized, malformedAmount, malformedBalance
  }

  struct Draft: Equatable {
    let source: Source
    let amount: Money
    let direction: Spending.Direction
    let balance: Money?
    let counterparty: String?
    let detail: String?
    let occurredAt: DateComponents?
    let accountHint: String?
    let reference: String?
  }

  /// Cross-source comparison, for example an in-app notification and an SMS alert
  /// describing the same movement. Ambiguity is a review outcome, never an automatic merge.
  enum Duplicate: Equatable {
    case sameEvent
    case distinct
    case needsReview
  }

  /// Fields present on both sides must agree; an equal balance confirms the same event.
  /// Without a shared balance the result stays `needsReview`, because two separate payments
  /// of the same amount in the same minute are possible.
  static func assessDuplicate(_ a: Draft, _ b: Draft) -> Duplicate {
    guard a.amount == b.amount, a.direction == b.direction else { return .distinct }
    if let lhs = a.accountHint, let rhs = b.accountHint, lhs != rhs { return .distinct }
    if let lhs = a.balance, let rhs = b.balance, lhs != rhs { return .distinct }
    if let lhs = a.occurredAt, let rhs = b.occurredAt, lhs != rhs { return .distinct }
    if a.balance != nil, b.balance != nil { return .sameEvent }
    return .needsReview
  }

  /// Duplicates can arrive seconds apart. The key uses the time printed in the message
  /// when there is one. Without it the delivery minute is a bucket, so two deliveries that
  /// straddle a minute boundary get different keys and a windowed match is still needed.
  struct DedupeKey: Hashable {
    let source: Source
    let normalizedBody: String
    let timeKey: String
  }

  /// Bank apps push one-time codes and passwords through the same channel as balance
  /// changes. A deny-list is a heuristic, not a guarantee, but a match is never recorded.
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
    case .mb: return try parseMB(body, currencyCode: currencyCode)
    case .tcb: return try parseTCB(title: title, body: body, currencyCode: currencyCode)
    case .ocb: return try parseOCB(body, currencyCode: currencyCode)
    case .tpb: return try parseTPB(body, currencyCode: currencyCode)
    }
  }

  static func dedupeKey(
    _ text: String, source: Source, receivedAt: Date, timeZone: TimeZone
  ) -> DedupeKey {
    let normalized = normalize(text)
    let timeKey: String
    if let printed = dateComponents(in: normalized) {
      let parts = [printed.year, printed.month, printed.day, printed.hour, printed.minute]
        .map { $0.map(String.init) ?? "?" }
      timeKey = "printed:" + parts.joined(separator: "-")
    } else {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = timeZone
      let start = calendar.startOfDay(for: receivedAt)
      let seconds = receivedAt.timeIntervalSince(start)
      timeKey = "received:\(start.timeIntervalSince1970 / 60)-\(Int(seconds / 60))"
    }
    return DedupeKey(source: source, normalizedBody: normalized, timeKey: timeKey)
  }

  static func normalize(_ text: String) -> String {
    text.precomposedStringWithCanonicalMapping
      .split(whereSeparator: { $0.isWhitespace })
      .joined(separator: " ")
  }

  // MB writes amounts with comma grouping ("10,000VND"), so the English locale applies.
  private static func parseMB(_ text: String, currencyCode: String) throws -> Draft {
    let normalized = normalize(text)
    guard normalized.hasPrefix("TK "), let gd = normalized.range(of: "GD:") else {
      throw ParseError.unrecognized
    }
    let afterGD = normalized[gd.upperBound...]
    guard let amountEnd = afterGD.range(of: "VND") else { throw ParseError.unrecognized }
    let amountText = afterGD[..<amountEnd.lowerBound].trimmingCharacters(in: .whitespaces)
    guard let sign = amountText.first, sign == "+" || sign == "-" else {
      throw ParseError.malformedAmount
    }
    let amount: Money
    do {
      amount = try AmountInput.parse(
        String(amountText.dropFirst()), currencyCode: currencyCode, locale: .english)
    } catch {
      throw ParseError.malformedAmount
    }

    // The memo is written by the sender: read the structured fields only before ND.
    let structured = normalized.components(separatedBy: "ND:").first ?? normalized

    var balance: Money?
    if let sd = structured.range(of: "SD:") {
      let rest = structured[sd.upperBound...]
      guard let balanceEnd = rest.range(of: "VND") else { throw ParseError.malformedBalance }
      let balanceText = rest[..<balanceEnd.lowerBound].trimmingCharacters(in: .whitespaces)
      do {
        balance = try AmountInput.parse(
          balanceText, currencyCode: currencyCode, locale: .english)
      } catch {
        throw ParseError.malformedBalance
      }
    }

    var counterparty: String?
    for marker in ["DEN:", "TU:"] {
      guard let range = structured.range(of: marker) else { continue }
      let tail = structured[range.upperBound...]
      let value = tail.split(separator: "|", maxSplits: 1).first.map(String.init) ?? String(tail)
      counterparty = value.trimmingCharacters(in: .whitespaces)
    }

    var detail: String?
    if let nd = normalized.range(of: "ND:") {
      detail = String(normalized[nd.upperBound...]).trimmingCharacters(in: .whitespaces)
    }

    var accountHint: String?
    if normalized.hasPrefix("TK ") {
      let tail = normalized.dropFirst(3)
      accountHint = tail.split(separator: "|", maxSplits: 1).first
        .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    return Draft(
      source: .mb,
      amount: amount,
      direction: sign == "+" ? .inflow : .outflow,
      balance: balance,
      counterparty: counterparty,
      detail: detail,
      occurredAt: dateComponents(in: structured),
      accountHint: accountHint,
      reference: nil)
  }

  /// Reads the first printed date and time: DD/MM/YY HH:mm, DD/MM HH:mm, or
  /// DD/MM/YY;HH:mm. A year is absent from some banks. It has no time zone, so it is not a Date.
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

  /// Parses a signed magnitude such as "+2,000 VND" or "-2.000VND".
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
