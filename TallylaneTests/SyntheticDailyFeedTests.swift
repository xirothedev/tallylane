#if canImport(Tallylane) && DEBUG
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticDailyFeedTests: XCTestCase {
    func testIncrementalSyntheticFeedUsesConfirmedSpendingAndKeepsCurrenciesSeparate() async throws
    {
      var receiver = SyntheticDailyFeed.Receiver()
      let events = SyntheticDailyFeed.fixtures
      let start = Date(timeIntervalSince1970: 1_738_368_000)
      let end = start.addingTimeInterval(28 * 86_400)
      for event in events.prefix(2) { try receiver.receive(event) }
      XCTAssertEqual(try receiver.totals(from: start, until: end), ["VND": 3_120_000])
      for event in events.dropFirst(2) { try receiver.receive(event) }
      XCTAssertEqual(
        try receiver.totals(from: start, until: end),
        ["VND": 3_725_000, "USD": 1_234, "SGD": 500])
      XCTAssertEqual(receiver.draftIDs, ["missing"])
      XCTAssertEqual(
        receiver.reviewIDs, ["review", "unclassified", "untrusted-text", "partial-review"])
    }

    func testRepeatedEventIDFailsWithoutCollapsingDistinctSimilarPurchases() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      let events = SyntheticDailyFeed.fixtures
      let start = Date(timeIntervalSince1970: 1_738_368_000)
      let end = start.addingTimeInterval(28 * 86_400)
      let first = try XCTUnwrap(events.first { $0.id == "bus-a" })
      let second = try XCTUnwrap(events.first { $0.id == "bus-b" })
      try receiver.receive(first)
      XCTAssertThrowsError(try receiver.receive(first)) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .duplicateID)
      }
      try receiver.receive(second)
      XCTAssertEqual(try receiver.totals(from: start, until: end), ["VND": 70_000])
    }

    func testHalfOpenPeriodAndInvalidDatesFailClosed() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      let events = SyntheticDailyFeed.fixtures
      for event in events { try receiver.receive(event) }
      let start = Date(timeIntervalSince1970: 1_738_368_000)
      let dayTwo = start.addingTimeInterval(2 * 86_400)
      XCTAssertEqual(try receiver.totals(from: start, until: dayTwo), ["VND": 3_120_000])
      XCTAssertThrowsError(try receiver.totals(from: start, until: start)) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .invalidDate)
      }
    }

    func testInvalidFixtureDoesNotReserveItsIDOrChangeTotals() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      let date = Date(timeIntervalSince1970: 1_738_368_000)
      let invalid = SyntheticDailyFeed.Event(
        id: "fixture", occurredAt: date, text: "Dữ liệu mẫu", minorUnits: -1,
        currency: "VND", direction: .outflow, meaning: .expense,
        amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true)
      XCTAssertThrowsError(try receiver.receive(invalid)) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .invalidAmount)
      }
      let corrected = SyntheticDailyFeed.Event(
        id: "fixture", occurredAt: date, text: "Dữ liệu mẫu", minorUnits: 1,
        currency: "VND", direction: .outflow, meaning: .expense,
        amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true)
      try receiver.receive(corrected)
      XCTAssertEqual(
        try receiver.totals(from: date, until: date.addingTimeInterval(1)), ["VND": 1])
    }

    func testOverflowFailsRatherThanReturningAnIncorrectTotal() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      let date = Date(timeIntervalSince1970: 1_738_368_000)
      for (id, value) in [("first", Int64.max), ("second", Int64(1))] {
        try receiver.receive(
          .init(
            id: id, occurredAt: date, text: "Dữ liệu mẫu", minorUnits: value,
            currency: "VND", direction: .outflow, meaning: .expense,
            amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true))
      }
      XCTAssertThrowsError(try receiver.totals(from: date, until: date.addingTimeInterval(1))) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
    }
  }
#endif
