#if DEBUG && os(iOS)
  import TallylanePrototype
  import XCTest

  @testable import Tallylane

  @MainActor
  final class OverviewSummaryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_990_400)  // 2026-12-11 19:00 +07

    func testOnlyConfirmedExpensesCountAndAnUnreviewedOutflowWithholdsTheTotal() throws {
      let summary = try summary(
        [
          try synced(100, "out", .expense), try synced(200, "out", .internalTransfer),
          try synced(400, "out", .duplicate), try synced(800, "out", nil),
          try synced(1_600, "in", .refund),
        ])

      XCTAssertEqual(summary.spent.first?.minorUnits, 100)
      XCTAssertEqual(summary.pendingCount, 1)
      XCTAssertNil(summary.totalMinorUnits)
    }

    func testMonthTotalNeedsEveryInput() throws {
      let rows = [try synced(100, "out", .expense)]

      XCTAssertEqual(try summary(rows).totalMinorUnits, 600)
      XCTAssertNil(try summary(rows, isComplete: false).totalMinorUnits)
      XCTAssertNil(try summary(rows, upcoming: []).totalMinorUnits)
    }

    func testTypedEntryMatchingASyncedExpenseIsFlagged() throws {
      let typed = OverviewSummary.Item(
        id: .recorded(UUID()), title: "", date: now, minorUnits: 100, currency: "VND",
        inflow: false, status: .expense)

      let summary = try summary([try synced(100, "out", .expense), typed])

      XCTAssertTrue(summary.mayCountTwice)
      XCTAssertNil(summary.totalMinorUnits)
    }

    func testSampleMonthStaysIncompleteWhileAnUpcomingAmountIsUnknown() throws {
      let samples = PrototypeStore(arguments: []).sources.map {
        OverviewSummary.Item(sample: $0, title: "")
      }
      let summary = try OverviewSummary(
        items: samples, upcoming: OverviewSummary.sampleUpcoming,
        now: try XCTUnwrap(samples.map(\.date).max()), isComplete: true)

      XCTAssertEqual(summary.spent.first?.minorUnits, 3_320_000)
      XCTAssertEqual(summary.remainingMinorUnits, 2_500_000)
      XCTAssertNil(summary.totalMinorUnits)
    }

    func testMissingDirectionOrAmountWithholdsTheTotal() throws {
      let unclear = transaction("100", nil, nil)
      XCTAssertTrue(unclear.hasUnreadableSpending)
      XCTAssertNil(try XCTUnwrap(OverviewSummary.Item(synced: unclear)).inflow)
      XCTAssertTrue(transaction(nil, "out", nil).hasUnreadableSpending)
      XCTAssertFalse(transaction(nil, "in", nil).hasUnreadableSpending)
      XCTAssertFalse(transaction("100", "out", nil).hasUnreadableSpending)

      let upcoming = [
        OverviewSummary.Upcoming(id: "water", symbol: "drop", minorUnits: 500, confirmed: true)
      ]
      let items = [try synced(100, "out", .expense)]
      let withheld = try OverviewSummary(
        items: items, unreadable: [now], upcoming: upcoming, now: now, isComplete: true)
      XCTAssertEqual(withheld.unreadableCount, 1)
      XCTAssertNil(withheld.totalMinorUnits)
      let earlier = try OverviewSummary(
        items: items, unreadable: [now.addingTimeInterval(-40 * 86_400)], upcoming: upcoming,
        now: now, isComplete: true)
      XCTAssertEqual(earlier.totalMinorUnits, 600)
    }

    func testAnEntryTypedAfterTheSamplesMovesTheMonth() {
      let typed = now.addingTimeInterval(40 * 86_400)
      let today = typed.addingTimeInterval(86_400)

      XCTAssertEqual(OverviewSummary.sampleNow(samples: [now], typed: [], now: today), now)
      XCTAssertEqual(
        OverviewSummary.sampleNow(samples: [now], typed: [typed], now: today), typed)
      XCTAssertEqual(OverviewSummary.sampleNow(samples: [now], typed: [typed], now: now), now)
    }

    private func summary(
      _ items: [OverviewSummary.Item],
      upcoming: [OverviewSummary.Upcoming] = [
        .init(id: "water", symbol: "drop", minorUnits: 500, confirmed: true)
      ],
      isComplete: Bool = true
    ) throws -> OverviewSummary {
      try OverviewSummary(items: items, upcoming: upcoming, now: now, isComplete: isComplete)
    }

    private func synced(_ amount: Int64, _ direction: String, _ decision: SepayDecision?)
      throws -> OverviewSummary.Item
    {
      try XCTUnwrap(
        OverviewSummary.Item(synced: transaction(String(amount), direction, decision)))
    }

    private func transaction(_ amount: String?, _ direction: String?, _ decision: SepayDecision?)
      -> SepayTransaction
    {
      SepayTransaction(
        id: UUID(), provider: "sepay", providerTransactionId: UUID().uuidString, bankCode: nil,
        accountNumber: nil, subAccount: nil, referenceCode: nil, content: nil, description: nil,
        direction: direction.flatMap(SepayTransactionDirection.init),
        amountMinorUnits: amount, accumulatedMinorUnits: nil, currency: "VND",
        occurredAt: nil, possibleDuplicate: decision == .duplicate, possibleDuplicateOfId: nil,
        receivedAt: now,
        review: decision.map { SepayReview(decision: $0, revision: 1, reviewedAt: now) })
    }
  }
#endif
