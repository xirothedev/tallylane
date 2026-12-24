#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class NotificationIngestTests: XCTestCase {
    private func draft(
      amount: Int64, direction: Spending.Direction, balance: Int64?, minute: Int
    ) throws -> NotificationInput.Draft {
      try NotificationFixtures.draft(
        amount: amount, direction: direction, balance: balance,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: minute),
        accountHint: "03xxx887")
    }

    func testReviewDraftOnlySuggestsAmountAndDirection() throws {
      let notification = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      let review = NotificationIngest.reviewDraft(notification)
      XCTAssertEqual(review.sign, .minus)
      guard case .suggested(let amount) = review.amount else {
        return XCTFail("Amount must stay suggested")
      }
      XCTAssertEqual(amount.minorUnits, 20_000)
      guard case .suggested(let direction) = review.direction else {
        return XCTFail("Direction must stay suggested")
      }
      XCTAssertEqual(direction, .outflow)
      XCTAssertEqual(review.meaning.confirmedValue, nil)
      XCTAssertNil(review.spendingEntry())
    }

    func testInflowUsesThePlusSign() throws {
      let notification = try draft(amount: 5_000, direction: .inflow, balance: 10_517, minute: 9)
      XCTAssertEqual(NotificationIngest.reviewDraft(notification).sign, .plus)
    }

    func testSameEventIsDropped() throws {
      let known = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      let incoming = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      XCTAssertEqual(NotificationIngest.route(incoming, against: [known]), .dropDuplicate)
    }

    func testAmbiguousPossibleDuplicateGoesToInbox() throws {
      let known = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      let incoming = try draft(amount: 20_000, direction: .outflow, balance: nil, minute: 35)
      XCTAssertEqual(NotificationIngest.route(incoming, against: [known]), .inbox)
    }

    func testNoKnownItemGoesToReview() throws {
      let incoming = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      XCTAssertEqual(NotificationIngest.route(incoming, against: []), .review)
    }

    func testUnparsedTextIsKeptForReview() {
      XCTAssertEqual(
        NotificationIngest.consume(body: "🎁 Chuyển 10K - Mở quà lớn!", source: .mbBank), .review)
    }

    func testOneTimeCodesAreMarkedSensitive() {
      XCTAssertEqual(
        NotificationIngest.consume(body: "Mã OTP của bạn là 123456", source: .mbBank), .sensitive)
    }

    func testParsedTextIsRecorded() throws {
      guard
        case .recorded(let draft) = NotificationIngest.consume(
          body: "TK <ACCOUNT>|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND", source: .mbBank)
      else {
        return XCTFail("Expected a recorded draft")
      }
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 20_000)
    }

    func testWindowedRouteCatchesADuplicateWhoseTextDiffers() throws {
      let known = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: nil,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35))
      let incoming = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: nil,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 36))
      let timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
      // The exact comparison rejects the different printed minutes; only the window can match.
      XCTAssertEqual(NotificationIngest.route(incoming, against: [known]), .review)
      // Without a balance the one-minute window is only a hint: Inbox, never a silent drop.
      XCTAssertEqual(
        NotificationIngest.route(incoming, against: [known], timeZone: timeZone), .inbox)
    }

    func testWindowedRouteDropsOnlyWithEqualBalances() throws {
      let known = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: 35_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35))
      let incoming = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: 35_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 36))
      let timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
      XCTAssertEqual(
        NotificationIngest.route(incoming, against: [known], timeZone: timeZone), .dropDuplicate)
    }

    func testYearlessPrintedTimeStaysAmbiguous() throws {
      let known = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: nil,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35))
      let incoming = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: nil,
        occurredAt: DateComponents(month: 12, day: 9, hour: 9, minute: 35))
      // A field only one message printed is unknown, not a disagreement.
      XCTAssertEqual(NotificationIngest.route(incoming, against: [known]), .inbox)
    }

    func testWindowedRouteKeepsDifferentBalancesApart() throws {
      let known = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: 35_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 35))
      let incoming = try NotificationFixtures.draft(
        amount: 20_000, direction: .outflow, balance: 15_517,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: 36))
      let timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
      XCTAssertEqual(
        NotificationIngest.route(incoming, against: [known], timeZone: timeZone), .review)
    }

    func testDistinctItemGoesToReview() throws {
      let known = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      let incoming = try draft(amount: 20_000, direction: .outflow, balance: 15_517, minute: 36)
      XCTAssertEqual(NotificationIngest.route(incoming, against: [known]), .review)
    }
  }
#endif
