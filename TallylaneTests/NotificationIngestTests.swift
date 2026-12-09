#if canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class NotificationIngestTests: XCTestCase {
    private func draft(
      amount: Int64, direction: Spending.Direction, balance: Int64?, minute: Int
    ) throws -> NotificationInput.Draft {
      let balanceMoney = try balance.map { try Money(minorUnits: $0, currencyCode: "VND") }
      return NotificationInput.Draft(
        source: .mb,
        amount: try Money(minorUnits: amount, currencyCode: "VND"),
        direction: direction,
        balance: balanceMoney,
        counterparty: nil,
        detail: nil,
        occurredAt: DateComponents(year: 2026, month: 12, day: 9, hour: 9, minute: minute),
        accountHint: "03xxx887",
        reference: nil)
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

    func testDistinctItemGoesToReview() throws {
      let known = try draft(amount: 20_000, direction: .outflow, balance: 35_517, minute: 35)
      let incoming = try draft(amount: 20_000, direction: .outflow, balance: 15_517, minute: 36)
      XCTAssertEqual(NotificationIngest.route(incoming, against: [known]), .review)
    }
  }
#endif
