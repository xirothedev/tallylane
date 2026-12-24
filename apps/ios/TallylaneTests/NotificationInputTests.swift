#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class NotificationInputTests: XCTestCase {

    func testMBOutflowWithRecipientBlock() throws {
      let text =
        "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND|DEN: BANH MI - PMC1|ND: an sang"
      let draft = try NotificationInput.parse(text, source: .mbBank)
      XCTAssertEqual(draft.source, .mbBank)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 20_000)
      XCTAssertEqual(draft.reading.movement.amount.currencyCode, "VND")
      XCTAssertEqual(draft.reading.movement.direction, .outflow)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 35_517)
      XCTAssertEqual(draft.counterparty, "BANH MI - PMC1")
      XCTAssertEqual(draft.reading.accountHint, "<ACCOUNT>")
      XCTAssertEqual(draft.detail, "an sang")
      XCTAssertEqual(
        draft.reading.occurredAt, DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35)
      )
    }

    func testMBInflowWithSenderBlock() throws {
      let text =
        "TK <ACCOUNT>|GD: +5,000VND 09/12/26 09:09 |SD: 10,517VND|TU: NGUYEN VAN A - 0123|ND: "
        + "chuyen tien"
      let draft = try NotificationInput.parse(text, source: .mbBank)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 5_000)
      XCTAssertEqual(draft.reading.movement.direction, .inflow)
      XCTAssertEqual(draft.counterparty, "NGUYEN VAN A - 0123")
    }

    func testMBFeeWithoutSpaceBeforeBalance() throws {
      let text =
        "TK <ACCOUNT>|GD: -35,200VND 09/12/26 09:39|SD:317VND|ND: HT PHI-THEHBTN-XXX-gd thu "
        + "phi thuong nien 35,200"
      let draft = try NotificationInput.parse(text, source: .mbBank)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 35_200)
      XCTAssertEqual(draft.reading.movement.direction, .outflow)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 317)
    }

    func testOneTimeCodeNotificationsAreRefused() {
      for text in [
        "Mã OTP của bạn là 123456", "ma xac thuc: 123456", "Mã xac thuc: 123456",
        "Your verification code is 123456",
      ] {
        XCTAssertThrowsError(try NotificationInput.parse(text, source: .mbBank)) { error in
          XCTAssertEqual(error as? NotificationInput.ParseError, .sensitiveCode)
        }
      }
    }

    func testOrdinaryWordsAreNotMistakenForCodes() {
      XCTAssertFalse(NotificationInput.containsSensitiveCode("Hotpot 20,000VND"))
      XCTAssertFalse(NotificationInput.containsSensitiveCode("TK 1|GD: -20,000VND"))
    }

    func testMemoFieldsNeverOverrideStructuredFields() throws {
      // The memo cannot supply left balance or replace the recipient block.
      let text =
        "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |DEN: SHOP - 1|ND: SD: 1VND TU: FAKE"
      let draft = try NotificationInput.parse(text, source: .mbBank)
      XCTAssertNil(draft.reading.movement.balance)
      XCTAssertEqual(draft.counterparty, "SHOP - 1")
    }

    func testMemoAmountsNeverOverrideStructuredFields() throws {
      // The memo is written by whoever sends the money; only the structured fields count.
      let text =
        "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND|ND: GD: +999,000VND SD: 1VND"
      let draft = try NotificationInput.parse(text, source: .mbBank)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 20_000)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 35_517)
    }

    func testMarketingNotificationIsRejected() {
      let text =
        "🎁 Chuyển 10K - Mở quà lớn!\n💸 Chuyển tiền từ 10K cho người khác\n🎉 Nhận ưu đãi trị "
        + "giá 5 TRIỆU"
      XCTAssertThrowsError(try NotificationInput.parse(text, source: .mbBank)) { error in
        XCTAssertEqual(error as? NotificationInput.ParseError, .unrecognized)
      }
    }

    func testEmptyAndUnsignedAmountsAreRejected() {
      XCTAssertThrowsError(try NotificationInput.parse("", source: .mbBank))
      XCTAssertThrowsError(
        try NotificationInput.parse(
          "TK <ACCOUNT>|GD: 20,000VND 09/12/26 09:35 |SD: 1VND", source: .mbBank)
      ) { error in
        XCTAssertEqual(error as? NotificationInput.ParseError, .malformedAmount)
      }
    }

    func testMalformedBalanceIsRejectedRatherThanDropped() {
      let text = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: abcVND|ND: x"
      XCTAssertThrowsError(try NotificationInput.parse(text, source: .mbBank)) { error in
        XCTAssertEqual(error as? NotificationInput.ParseError, .malformedBalance)
      }
    }

    func testDuplicateDeliveredSecondsApartSharesAKey() {
      let body = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND|DEN: BANH MI - PMC1"
      let first = Date(timeIntervalSince1970: 1_765_240_000)
      let second = first.addingTimeInterval(1)
      XCTAssertEqual(
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: first),
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: second))
    }

    func testPrintedTimeKeepsTheKeyAcrossADeliveryMinuteBoundary() {
      // The same message printed at 09:35, delivered at 09:35:59 and 09:36:01.
      let body = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND"
      let before = Date(timeIntervalSince1970: 1_765_240_000)
      let after = before.addingTimeInterval(2)
      XCTAssertEqual(
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: before),
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: after))
    }

    func testWithoutAPrintedTimeTheDeliveryMinuteSeparatesKeys() {
      let body = "TK <ACCOUNT>|GD: -20,000VND |SD: 35,517VND"
      let first = Date(timeIntervalSince1970: 1_765_240_000)
      let nextMinute = first.addingTimeInterval(60)
      XCTAssertNotEqual(
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: first),
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: nextMinute))
    }

    func testDifferentBodyChangesTheKey() {
      let body = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND"
      let otherBody = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 30,000VND"
      let time = Date(timeIntervalSince1970: 1_765_240_000)
      XCTAssertNotEqual(
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: time),
        NotificationInput.dedupeKey(otherBody, source: .mbBank, receivedAt: time))
    }

    func testTwoTransactionsWithTheSameAmountInTheSameMinuteStayDistinct() {
      // Same amount and minute, different remaining balance: dedupe must not merge them.
      let first = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND|ND: left"
      let second = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 15,517VND|ND: right"
      let time = Date(timeIntervalSince1970: 1_765_240_000)
      XCTAssertNotEqual(
        NotificationInput.dedupeKey(first, source: .mbBank, receivedAt: time),
        NotificationInput.dedupeKey(second, source: .mbBank, receivedAt: time))
    }

    private func assess(
      _ left: NotificationInput.Draft, _ right: NotificationInput.Draft
    ) -> NotificationInput.Match {
      left.isDuplicate(of: right)
    }

    private func draft(
      amount: Int64, direction: Spending.Direction, balance: Int64?, occurredAt: DateComponents?,
      accountHint: String?
    ) throws -> NotificationInput.Draft {
      try NotificationFixtures.draft(
        amount: amount, direction: direction, balance: balance, occurredAt: occurredAt,
        accountHint: accountHint)
    }

    func testSameAmountDirectionAndBalanceAreTheSameEvent() throws {
      let app = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35),
        accountHint: "03xxx887")
      let sms = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35),
        accountHint: "03xxx887")
      XCTAssertEqual(assess(app, sms), .same)
    }

    func testDifferentBalanceIsDistinct() throws {
      let first = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517, occurredAt: nil, accountHint: nil)
      let second = try draft(
        amount: 20_000, direction: .outflow, balance: 15_517, occurredAt: nil, accountHint: nil)
      XCTAssertEqual(assess(first, second), .distinct)
    }

    func testWithoutASharedBalanceItNeedsReview() throws {
      let app = try draft(
        amount: 20_000, direction: .outflow, balance: nil,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35),
        accountHint: "03xxx887")
      let sms = try draft(
        amount: 20_000, direction: .outflow, balance: nil,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35),
        accountHint: "03xxx887")
      XCTAssertEqual(assess(app, sms), .possible)
    }

    func testSameBalanceOnDifferentAccountsIsDistinct() throws {
      let first = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517, occurredAt: nil,
        accountHint: "03xxx887")
      let second = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517, occurredAt: nil,
        accountHint: "00xxx881")
      XCTAssertEqual(assess(first, second), .distinct)
    }

    func testDifferentAmountDirectionOrDateIsDistinct() throws {
      let date = DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35)
      let base = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517, occurredAt: date, accountHint: nil)
      let otherAmount = try draft(
        amount: 20_001, direction: .outflow, balance: 35_517, occurredAt: date, accountHint: nil)
      let otherDirection = try draft(
        amount: 20_000, direction: .inflow, balance: 35_517, occurredAt: date, accountHint: nil)
      let otherDate = try draft(
        amount: 20_000, direction: .outflow, balance: 35_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 36),
        accountHint: nil)
      XCTAssertEqual(assess(base, otherAmount), .distinct)
      XCTAssertEqual(assess(base, otherDirection), .distinct)
      XCTAssertEqual(assess(base, otherDate), .distinct)
    }

    func testDedupeKeyUsesThePrintedTimeAsAValue() {
      let body = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND"
      let key = NotificationInput.dedupeKey(
        body, source: .mbBank, receivedAt: Date(timeIntervalSince1970: 0))
      XCTAssertEqual(key.time, .printed(year: 2026, month: 12, day: 9, hour: 9, minute: 35))
    }

    func testWhitespaceVariantsNormalizeToTheSameKey() {
      let body = "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND"
      let variant = "TK  <ACCOUNT>|GD: -20,000VND\n09/12/26 09:35  |SD:  35,517VND "
      let time = Date(timeIntervalSince1970: 1_765_240_000)
      XCTAssertEqual(
        NotificationInput.dedupeKey(body, source: .mbBank, receivedAt: time),
        NotificationInput.dedupeKey(variant, source: .mbBank, receivedAt: time))
    }
  }
#endif
