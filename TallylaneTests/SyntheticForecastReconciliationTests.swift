#if DEBUG && canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticForecastReconciliationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_738_368_000)

    func testPaymentsFromDifferentMonthsReduceOneOccurrence() async throws {
      let occurrence = UUID()
      let result = try SyntheticForecastReconciliation.reconcile(
        occurrences: [plan(occurrence, 1_000_000)],
        payments: [
          payment(
            400_000, occurredAt: now.addingTimeInterval(-40 * 86_400),
            parts: [(occurrence, 400_000)]),
          payment(100_000, occurredAt: now.addingTimeInterval(-10), parts: [(occurrence, 100_000)]),
        ], asOf: now)
      XCTAssertEqual(
        result.occurrences[occurrence],
        .init(paidMinorUnits: 500_000, remainingMinorUnits: 500_000, excessMinorUnits: 0))
      XCTAssertTrue(result.partlyAllocatedPayments.isEmpty)
    }

    func testOnePaymentCanBeExplicitlySplitAcrossOccurrences() async throws {
      let first = UUID()
      let second = UUID()
      let result = try SyntheticForecastReconciliation.reconcile(
        occurrences: [plan(first, 1_000), plan(second, 700)],
        payments: [payment(1_500, parts: [(first, 1_000), (second, 500)])], asOf: now)
      XCTAssertEqual(result.occurrences[first]?.remainingMinorUnits, 0)
      XCTAssertEqual(result.occurrences[second]?.remainingMinorUnits, 200)
      XCTAssertTrue(result.partlyAllocatedPayments.isEmpty)
    }

    func testOverpaymentIsVisibleAndUnallocatedRemainderRequiresReview() async throws {
      let occurrence = UUID()
      let paid = try payment(1_300, parts: [(occurrence, 1_200)])
      let result = try SyntheticForecastReconciliation.reconcile(
        occurrences: [plan(occurrence, 1_000)], payments: [paid], asOf: now)
      XCTAssertEqual(
        result.occurrences[occurrence],
        .init(paidMinorUnits: 1_200, remainingMinorUnits: 0, excessMinorUnits: 200))
      XCTAssertEqual(result.partlyAllocatedPayments, [paid.id])
    }

    func testRejectsOverallocatedDuplicateAndUnknownOccurrence() async throws {
      let occurrence = UUID()
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100)],
          payments: [payment(100, parts: [(occurrence, 101)])], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .overallocatedPayment)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100)],
          payments: [payment(100, parts: [(occurrence, 50), (occurrence, 50)])], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .duplicateID)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100)],
          payments: [payment(100, parts: [(UUID(), 100)])], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .unknownOccurrence)
      }
    }

    func testRejectsCurrencyMismatchFutureDateAndOverflow() async throws {
      let occurrence = UUID()
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100, currency: "VND")],
          payments: [payment(100, currency: "USD", parts: [(occurrence, 100)])], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .currencyMismatch)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100)],
          payments: [
            payment(100, occurredAt: now.addingTimeInterval(1), parts: [(occurrence, 100)])
          ],
          asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .invalidDate)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, .max)],
          payments: [
            payment(.max, parts: [(occurrence, .max)]), payment(1, parts: [(occurrence, 1)]),
          ],
          asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .overflow)
      }
    }

    func testRejectsInvalidAmountsDatesAndDuplicateRecords() async throws {
      let occurrence = UUID()
      let paid = try payment(100, parts: [(occurrence, 100)])
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100)], payments: [paid, paid], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .duplicateID)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, -1)], payments: [], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .invalidAmount)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(occurrence, 100)],
          payments: [payment(100, parts: [(occurrence, 0)])], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .invalidAmount)
      }
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [], payments: [], asOf: Date(timeIntervalSince1970: .nan))
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .invalidDate)
      }
    }

    func testRejectsOverflowWhileAddingPartsOfOnePayment() async throws {
      let first = UUID()
      let second = UUID()
      XCTAssertThrowsError(
        try SyntheticForecastReconciliation.reconcile(
          occurrences: [plan(first, .max), plan(second, 1)],
          payments: [payment(.max, parts: [(first, .max), (second, 1)])], asOf: now)
      ) {
        XCTAssertEqual($0 as? SyntheticForecastReconciliation.Error, .overflow)
      }
    }

    private func plan(_ id: UUID, _ amount: Int64, currency: String = "VND") throws
      -> SyntheticForecastReconciliation.Occurrence
    {
      .init(id: id, estimate: try Money(minorUnits: amount, currencyCode: currency))
    }

    private func payment(
      _ amount: Int64, currency: String = "VND", occurredAt: Date? = nil,
      parts: [(UUID, Int64)]
    ) throws -> SyntheticForecastReconciliation.Payment {
      .init(
        id: UUID(), amount: try Money(minorUnits: amount, currencyCode: currency),
        occurredAt: occurredAt ?? now,
        allocations: parts.map { .init(occurrence: $0.0, minorUnits: $0.1) })
    }
  }
#endif
