import Foundation

// Formats ported from the upstream reference fixtures of my-money-went-bot (MIT,
// handlers/noti_parser*.py). They are written against that project's anonymized real
// samples, not against our device evidence: a bank parser is claimed only after our
// own samples pass fixtures.
extension NotificationInput {
  /// The "Label: value" shape shared by line-structured bank pushes.
  struct LabelledLines {
    let rawLines: [String]
    let entries: [(label: String, value: String)]

    init(_ body: String) {
      rawLines = body.split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
      entries = rawLines.map { line in
        guard let colon = line.firstIndex(of: ":") else { return ("", line) }
        let label = String(line[..<colon]).folding(
          options: [.diacriticInsensitive, .caseInsensitive],
          locale: Locale(identifier: "vi_VN")
        ).trimmingCharacters(in: .whitespaces)
        return (
          label, String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
        )
      }
    }

    func value(for label: String) -> String? {
      entries.first { $0.label == label }?.value
    }

    /// The first line labelled 'label' and every line after it.
    func labelledBlock(_ label: String) -> String? {
      guard let index = entries.firstIndex(where: { $0.label == label }) else { return nil }
      let block = ([entries[index].value] + rawLines[(index + 1)...])
        .joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
      return block.isEmpty ? nil : block
    }

    /// Every line after the first one labelled 'label', as the sender wrote them.
    func memo(after label: String) -> String? {
      guard let index = entries.firstIndex(where: { $0.label == label }) else { return nil }
      let memo = rawLines[(index + 1)...].joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      return memo.isEmpty ? nil : memo
    }
  }

  // MARK: - MB Bank

  /// MB OTT balance change: TK|GD: signed amount and time|SD: balance|DEN/TU|ND: memo.
  static func parseMB(_ text: String, currencyCode: String) throws -> Draft {
    let normalized = normalize(text)
    guard normalized.hasPrefix("TK "), let amountMarker = normalized.range(of: "GD:") else {
      throw ParseError.unrecognized
    }
    let afterGD = normalized[amountMarker.upperBound...]
    guard let amountEnd = afterGD.range(of: "VND") else { throw ParseError.unrecognized }
    let (direction, amount) = try signedAmount(
      String(afterGD[..<amountEnd.lowerBound]), currencyCode: currencyCode, locale: .english)

    // The memo is written by the sender: read the structured fields only before ND.
    let structured = normalized.components(separatedBy: "ND:").first ?? normalized

    var balance: Money?
    if let balanceMarker = structured.range(of: "SD:") {
      let rest = structured[balanceMarker.upperBound...]
      guard let end = rest.range(of: "VND") else { throw ParseError.malformedBalance }
      do {
        balance = try AmountInput.parse(
          stripCurrency(String(rest[..<end.lowerBound])), currencyCode: currencyCode,
          locale: .english)
      } catch {
        throw ParseError.malformedBalance
      }
    }

    var counterparty: String?
    for marker in ["DEN:", "TU:"] {
      guard let range = structured.range(of: marker) else { continue }
      let tail = structured[range.upperBound...]
      counterparty =
        (tail.split(separator: "|", maxSplits: 1).first.map(String.init) ?? String(tail))
        .trimmingCharacters(in: .whitespaces)
    }

    var detail: String?
    if let noteMarker = normalized.range(of: "ND:") {
      detail = String(normalized[noteMarker.upperBound...]).trimmingCharacters(in: .whitespaces)
    }

    var accountHint: String?
    if normalized.hasPrefix("TK ") {
      accountHint = normalized.dropFirst(3).split(separator: "|", maxSplits: 1).first
        .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    return Draft(
      source: .mbBank,
      reading: Reading(
        movement: Movement(amount: amount, direction: direction, balance: balance),
        occurredAt: dateComponents(in: structured), accountHint: accountHint),
      counterparty: counterparty, detail: detail, reference: nil)
  }

  // MARK: - Techcombank

  /// Techcombank push: amount and direction in the title, then Account, Balance, memo.
  static func parseTCB(title: String, body: String, currencyCode: String) throws -> Draft {
    let (direction, amount) = try signedAmount(
      title, currencyCode: currencyCode, locale: .english)
    let lines = LabelledLines(body)
    guard let account = lines.value(for: "account"), account.count >= 4,
      account.suffix(4).allSatisfy({ $0.isNumber }),
      let balanceText = lines.value(for: "balance")
    else { throw ParseError.unrecognized }
    let balance: Money
    do {
      balance = try AmountInput.parse(
        stripCurrency(balanceText), currencyCode: currencyCode, locale: .english)
    } catch {
      throw ParseError.malformedBalance
    }
    return Draft(
      source: .tcb,
      reading: Reading(
        movement: Movement(amount: amount, direction: direction, balance: balance),
        occurredAt: nil, accountHint: account),
      counterparty: nil, detail: lines.memo(after: "balance"), reference: nil)
  }

  // MARK: - OCB

  /// OCB OMNI push: date line, then labelled facts, memo possibly spanning lines.
  static func parseOCB(_ body: String, currencyCode: String) throws -> Draft {
    let lines = LabelledLines(body)
    guard let first = lines.rawLines.first,
      first.allSatisfy({ $0.isNumber || $0 == "/" || $0 == " " || $0 == ":" }),
      let occurredAt = dateComponents(in: first),
      let amountText = lines.value(for: "so tien")
    else { throw ParseError.unrecognized }
    let (direction, amount) = try signedAmount(
      amountText, currencyCode: currencyCode, locale: .english)
    var balance: Money?
    if let balanceText = lines.value(for: "so du") {
      do {
        balance = try AmountInput.parse(
          stripCurrency(balanceText), currencyCode: currencyCode, locale: .english)
      } catch {
        throw ParseError.malformedBalance
      }
    }
    return Draft(
      source: .ocb,
      reading: Reading(
        movement: Movement(amount: amount, direction: direction, balance: balance),
        occurredAt: occurredAt, accountHint: lines.value(for: "tai khoan")),
      counterparty: nil, detail: lines.labelledBlock("noi dung"), reference: nil)
  }

  // MARK: - TPBank

  /// TPBank push: date line, TK, PS, SD, SD KHA DUNG, optional ND memo, SO GD last.
  static func parseTPB(_ body: String, currencyCode: String) throws -> Draft {
    let lines = LabelledLines(body)
    guard lines.rawLines.count >= 6 else { throw ParseError.unrecognized }
    let first = lines.rawLines[0]
    guard first.lowercased().hasPrefix("(tpbank):") else { throw ParseError.unrecognized }
    let dateText = first.dropFirst("(TPBank):".count)
      .replacingOccurrences(of: ";", with: " ")
      .trimmingCharacters(in: .whitespaces)
    guard let occurredAt = dateComponents(in: dateText),
      let account = lines.value(for: "tk"), account.count >= 4,
      account.suffix(4).allSatisfy({ $0.isNumber }),
      let amountText = lines.value(for: "ps"),
      let balanceText = lines.value(for: "sd"),
      lines.value(for: "sd kha dung") != nil,
      let last = lines.entries.last, last.label == "so gd"
    else { throw ParseError.unrecognized }
    let (direction, amount) = try signedAmount(
      amountText, currencyCode: currencyCode, locale: .vietnamese)
    let balance: Money
    do {
      balance = try AmountInput.parse(
        stripCurrency(balanceText), currencyCode: currencyCode, locale: .vietnamese)
    } catch {
      throw ParseError.malformedBalance
    }
    var memo: String?
    if let noteIndex = lines.entries.firstIndex(where: { $0.label == "nd" }) {
      let text = lines.rawLines[(noteIndex + 1)..<(lines.rawLines.count - 1)].joined(
        separator: "\n"
      )
      .trimmingCharacters(in: .whitespacesAndNewlines)
      memo = text.isEmpty ? nil : text
    }
    return Draft(
      source: .tpb,
      reading: Reading(
        movement: Movement(amount: amount, direction: direction, balance: balance),
        occurredAt: occurredAt, accountHint: account),
      counterparty: nil, detail: memo, reference: last.value)
  }

  // MARK: - Generic

  /// Last resort for an app without a verified parser.
  ///
  /// It finds one signed currency amount and nothing else; the caller must send the item to review.
  static func parseGeneric(_ text: String, currencyCode: String) throws -> Draft {
    let normalized = normalize(text)
    guard let match = normalized.firstMatch(of: /([+\-])\s*([0-9][0-9.,]*)\s*(?:VND|₫)/) else {
      throw ParseError.unrecognized
    }
    let direction: Spending.Direction = String(match.1) == "+" ? .inflow : .outflow
    let digits = String(match.2)
    let amount: Money
    do {
      amount = try AmountInput.parse(digits, currencyCode: currencyCode, locale: .english)
    } catch {
      amount = try AmountInput.parse(digits, currencyCode: currencyCode, locale: .vietnamese)
    }
    return Draft(
      source: .other,
      reading: Reading(
        movement: Movement(amount: amount, direction: direction, balance: nil),
        occurredAt: dateComponents(in: normalized), accountHint: nil),
      counterparty: nil, detail: normalized, reference: nil)
  }
}
