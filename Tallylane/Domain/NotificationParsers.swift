import Foundation

// Formats of the other pilot banks, ported from the upstream reference fixtures of
// my-money-went-bot (MIT, handlers/noti_parser_tcb.py, noti_parser_ocb.py, noti_parser_tpb.py).
// They are written against that project's anonymized real samples, not against our device
// evidence: a bank parser is claimed only after our own samples pass fixtures.
extension NotificationInput {
  /// Techcombank push: amount and direction in the title, then Account, Balance, memo.
  static func parseTCB(title: String, body: String, currencyCode: String) throws -> Draft {
    let titleText = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let (direction, amount) = try signedAmount(titleText, currencyCode: currencyCode, locale: .english)

    let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespaces) }
    guard lines.count >= 2,
      lines[0].lowercased().hasPrefix("account:"),
      lines[1].lowercased().hasPrefix("balance:")
    else { throw ParseError.unrecognized }

    let account = lines[0].dropFirst("Account:".count).trimmingCharacters(in: .whitespaces)
    guard account.count >= 4, account.suffix(4).allSatisfy({ $0.isNumber }) else {
      throw ParseError.unrecognized
    }
    let balance: Money
    do {
      balance = try AmountInput.parse(
        stripCurrency(String(lines[1].dropFirst("Balance:".count))), currencyCode: currencyCode,
        locale: .english)
    } catch {
      throw ParseError.malformedBalance
    }
    let memo = lines.dropFirst(2).joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return Draft(
      source: .tcb, amount: amount, direction: direction, balance: balance,
      counterparty: nil, detail: memo.isEmpty ? nil : memo, occurredAt: nil,
      accountHint: account, reference: nil)
  }

  /// OCB OMNI push: one labelled fact per line, memo possibly spanning lines.
  static func parseOCB(_ body: String, currencyCode: String) throws -> Draft {
    let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    guard let first = lines.first,
      first.allSatisfy({ $0.isNumber || $0 == "/" || $0 == " " || $0 == ":" }),
      let occurredAt = dateComponents(in: first)
    else { throw ParseError.unrecognized }

    var account: String?
    var amount: Money?
    var direction: Spending.Direction?
    var balance: Money?
    var memo: String?
    for line in lines.dropFirst() {
      if line.hasPrefix("Tài khoản:") {
        account = line.dropFirst("Tài khoản:".count).trimmingCharacters(in: .whitespaces)
      } else if line.hasPrefix("Số tiền:") {
        let parsed = try signedAmount(
          String(line.dropFirst("Số tiền:".count)), currencyCode: currencyCode, locale: .english)
        direction = parsed.0
        amount = parsed.1
      } else if line.hasPrefix("Số dư:") {
        do {
          balance = try AmountInput.parse(
            stripCurrency(String(line.dropFirst("Số dư:".count))), currencyCode: currencyCode,
            locale: .english)
        } catch {
          throw ParseError.malformedBalance
        }
      } else if line.hasPrefix("Nội dung:") {
        memo = String(line.dropFirst("Nội dung:".count)).trimmingCharacters(in: .whitespaces)
      } else if memo != nil {
        memo = [memo, line].compactMap { $0 }.joined(separator: "\n")
      }
    }
    guard let amount, let direction else { throw ParseError.malformedAmount }
    return Draft(
      source: .ocb, amount: amount, direction: direction, balance: balance,
      counterparty: nil, detail: memo, occurredAt: occurredAt, accountHint: account,
      reference: nil)
  }

  /// TPBank push: labelled lines; the bank's transaction number is the last line only.
  static func parseTPB(_ body: String, currencyCode: String) throws -> Draft {
    let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    guard let first = lines.first, first.hasPrefix("(TPBank):") else {
      throw ParseError.unrecognized
    }
    let dateText = first.dropFirst("(TPBank):".count)
      .replacingOccurrences(of: ";", with: " ")
      .trimmingCharacters(in: .whitespaces)
    let occurredAt = dateComponents(in: dateText)

    var account: String?
    var amount: Money?
    var direction: Spending.Direction?
    var balance: Money?
    var memoParts: [String] = []
    var reference: String?
    for line in lines.dropFirst() {
      if line.hasPrefix("TK:") {
        account = line.dropFirst("TK:".count).trimmingCharacters(in: .whitespaces)
      } else if line.hasPrefix("PS:") {
        let parsed = try signedAmount(
          String(line.dropFirst("PS:".count)), currencyCode: currencyCode, locale: .vietnamese)
        direction = parsed.0
        amount = parsed.1
      } else if line.hasPrefix("SD:") {
        do {
          balance = try AmountInput.parse(
            stripCurrency(String(line.dropFirst("SD:".count))), currencyCode: currencyCode,
            locale: .vietnamese)
        } catch {
          throw ParseError.malformedBalance
        }
      } else if line.hasPrefix("ND:") {
        memoParts = [String(line.dropFirst("ND:".count)).trimmingCharacters(in: .whitespaces)]
      } else if line.hasPrefix("SO GD:") {
        if line == lines.last {
          reference = line.dropFirst("SO GD:".count).trimmingCharacters(in: .whitespaces)
        } else {
          memoParts.append(line)
        }
      } else if !memoParts.isEmpty {
        memoParts.append(line)
      }
    }
    guard let amount, let direction else { throw ParseError.malformedAmount }
    let memo = memoParts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    return Draft(
      source: .tpb, amount: amount, direction: direction, balance: balance,
      counterparty: nil, detail: memo.isEmpty ? nil : memo, occurredAt: occurredAt,
      accountHint: account, reference: reference)
  }
}
