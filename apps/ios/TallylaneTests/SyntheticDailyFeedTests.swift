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
      XCTAssertEqual(receiver.draftIDs, ["missing", "unclassified", "untrusted-text"])
      XCTAssertEqual(receiver.reviewIDs, ["review", "partial-review"])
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

    func testMissingDirectionMeaningOrResolvedMeaningBecomesDraft() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      try receiver.receive(EventFixture(id: "missing-direction", direction: nil).event())
      try receiver.receive(EventFixture(id: "missing-meaning", meaning: nil).event())
      try receiver.receive(EventFixture(id: "unresolved-meaning", meaning: .unknown).event())
      XCTAssertEqual(
        receiver.draftIDs, ["missing-direction", "missing-meaning", "unresolved-meaning"])
      XCTAssertTrue(receiver.reviewIDs.isEmpty)
      XCTAssertEqual(
        try receiver.totals(
          from: EventFixture.date, until: EventFixture.date.addingTimeInterval(1)), [:])
    }

    func testAmountlessEventIsDraftBeforeCurrencyValidation() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      // Existing behavior: the missing-amount path returns before Money validates
      // currency. Whether an unusable currency should invalidate an amount-less draft
      // is an unresolved product policy, not decided by this test.
      try receiver.receive(
        EventFixture(id: "amountless-unknown-currency", minorUnits: nil, currency: "ZZZ").event())
      XCTAssertEqual(receiver.draftIDs, ["amountless-unknown-currency"])
      XCTAssertTrue(receiver.reviewIDs.isEmpty)
      let date = EventFixture.date
      XCTAssertEqual(try receiver.totals(from: date, until: date.addingTimeInterval(1)), [:])
    }

    func testPresentButUnconfirmedFieldsRemainSeparateReviewAndDoNotCount() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      try receiver.receive(EventFixture(id: "amount", amountConfirmed: false).event())
      try receiver.receive(EventFixture(id: "direction", directionConfirmed: false).event())
      try receiver.receive(EventFixture(id: "meaning", meaningConfirmed: false).event())
      XCTAssertEqual(receiver.reviewIDs, ["amount", "direction", "meaning"])
      XCTAssertTrue(receiver.draftIDs.isEmpty)
      XCTAssertEqual(
        try receiver.totals(
          from: EventFixture.date, until: EventFixture.date.addingTimeInterval(1)), [:])
    }

    func testDraftReplayIsRejectedAndIndependentSameLookingEventIsKept() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      let draft = EventFixture(id: "draft", direction: nil).event()
      try receiver.receive(draft)
      XCTAssertThrowsError(try receiver.receive(draft)) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .duplicateID)
      }
      try receiver.receive(EventFixture(id: "independent", direction: nil).event())
      XCTAssertEqual(receiver.draftIDs, ["draft", "independent"])
      XCTAssertEqual(
        try receiver.totals(
          from: EventFixture.date, until: EventFixture.date.addingTimeInterval(1)), [:])
    }

    func testInvalidEventsDoNotMutateStateOrReserveTheirIDs() async throws {
      var receiver = SyntheticDailyFeed.Receiver()
      XCTAssertThrowsError(
        try receiver.receive(EventFixture(id: "amount", minorUnits: 0).event())
      ) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .invalidAmount)
      }
      XCTAssertThrowsError(
        try receiver.receive(EventFixture(id: "currency", currency: "ZZZ").event())
      ) {
        XCTAssertEqual($0 as? Money.ValidationError, .unknownCurrency)
      }
      XCTAssertThrowsError(
        try receiver.receive(
          EventFixture(id: "date", occurredAt: Date(timeIntervalSinceReferenceDate: .nan)).event())
      ) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .invalidDate)
      }
      // A missing amount with an invalid date still fails date validation first.
      XCTAssertThrowsError(
        try receiver.receive(
          EventFixture(
            id: "missing-with-bad-date", minorUnits: nil,
            occurredAt: Date(timeIntervalSinceReferenceDate: .infinity)
          ).event())
      ) {
        XCTAssertEqual($0 as? SyntheticDailyFeed.Error, .invalidDate)
      }
      XCTAssertTrue(receiver.draftIDs.isEmpty)
      XCTAssertTrue(receiver.reviewIDs.isEmpty)
      XCTAssertEqual(
        try receiver.totals(
          from: EventFixture.date, until: EventFixture.date.addingTimeInterval(1)), [:])

      // The rejected events reserved no IDs or state; corrected events succeed.
      try receiver.receive(EventFixture(id: "amount").event())
      try receiver.receive(EventFixture(id: "currency").event())
      try receiver.receive(EventFixture(id: "date").event())
      try receiver.receive(EventFixture(id: "missing-with-bad-date").event())
      XCTAssertTrue(receiver.reviewIDs.isEmpty)
      XCTAssertEqual(
        try receiver.totals(
          from: EventFixture.date, until: EventFixture.date.addingTimeInterval(1)),
        ["VND": 200_000])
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

    private struct EventFixture {
      static let date = Date(timeIntervalSince1970: 1_738_368_000)

      let id: String
      var minorUnits: Int64? = 50_000
      var currency = "VND"
      var direction: Spending.Direction? = .outflow
      var meaning: Spending.Meaning? = .expense
      var amountConfirmed = true
      var directionConfirmed = true
      var meaningConfirmed = true
      var occurredAt: Date?

      func event() -> SyntheticDailyFeed.Event {
        SyntheticDailyFeed.Event(
          id: id, occurredAt: occurredAt ?? Self.date, text: "Dữ liệu mẫu",
          minorUnits: minorUnits, currency: currency, direction: direction, meaning: meaning,
          amountConfirmed: amountConfirmed, directionConfirmed: directionConfirmed,
          meaningConfirmed: meaningConfirmed)
      }
    }
  }
#endif
