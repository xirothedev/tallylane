#if DEBUG && canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticForecastTests {
    func testSeparatesCurrenciesAndRetainsSourcesAndAssumptions() async throws {
      let vndOccurrence = UUID()
      let vndCandidate = try candidate(6_000_000, "VND")
      let usdCandidate = try candidate(225, "USD")
      let actual = try expense(4_000_000, "VND")
      let result = try calculate(
        actual: [actual],
        remaining: [
          .init(
            occurrence: vndOccurrence, currencyCode: "VND", candidates: [vndCandidate],
            selectedCandidate: vndCandidate.id),
          .init(
            occurrence: UUID(), currencyCode: "USD", candidates: [usdCandidate],
            selectedCandidate: usdCandidate.id),
        ], coverageComplete: true)
      let vnd = try XCTUnwrap(result["VND"])
      XCTAssertEqual(vnd.actualMinorUnits, 4_000_000)
      XCTAssertEqual(vnd.knownRemainingMinorUnits, 6_000_000)
      XCTAssertEqual(vnd.totalMinorUnits, 10_000_000)
      XCTAssertEqual(vnd.actual.first?.sources, actual.sources)
      XCTAssertEqual(vnd.remaining.first?.sources, vndCandidate.sources)
      XCTAssertEqual(vnd.remaining.first?.assumptions, vndCandidate.assumptions)
      XCTAssertEqual(result["USD"]?.totalMinorUnits, 225)
    }

    func testSettledOccurrenceDoesNotCountAnyEstimateAgain() async throws {
      let occurrence = UUID()
      let actual = try expense(120_000, "VND", settled: occurrence)
      let recurring = try candidate(120_000, "VND")
      let bill = try candidate(125_000, "VND")
      let result = try calculate(
        actual: [actual],
        remaining: [
          .init(
            occurrence: occurrence, currencyCode: "VND", candidates: [recurring, bill],
            selectedCandidate: nil)
        ], coverageComplete: true)
      XCTAssertEqual(result["VND"]?.actualMinorUnits, 120_000)
      XCTAssertEqual(result["VND"]?.knownRemainingMinorUnits, 0)
      XCTAssertEqual(result["VND"]?.totalMinorUnits, 120_000)
      XCTAssertTrue(try XCTUnwrap(result["VND"]).unresolvedOccurrences.isEmpty)
    }

    func testUnselectedAlternativesAndUnconfirmedFieldsDoNotProduceTotal() async throws {
      let occurrence = UUID()
      let first = try candidate(100, "VND")
      let second = try candidate(200, "VND")
      let review = try expense(50, "VND", confirmed: false)
      let result = try calculate(
        actual: [try expense(300, "VND"), review],
        remaining: [
          .init(
            occurrence: occurrence, currencyCode: "VND", candidates: [first, second],
            selectedCandidate: nil)
        ], coverageComplete: true)
      XCTAssertEqual(result["VND"]?.actualMinorUnits, 300)
      XCTAssertEqual(result["VND"]?.knownRemainingMinorUnits, 0)
      XCTAssertNil(result["VND"]?.totalMinorUnits)
      XCTAssertEqual(result["VND"]?.unresolvedOccurrences, [occurrence])
      XCTAssertEqual(result["VND"]?.transactionsNeedingReview, [review.id])
    }

    func testMissingCoverageSuppressesTotalEvenWhenKnownValuesExist() async throws {
      let result = try calculate(
        actual: [expense(100, "VND")], remaining: [], coverageComplete: false)
      XCTAssertEqual(result["VND"]?.actualMinorUnits, 100)
      XCTAssertNil(result["VND"]?.totalMinorUnits)
    }

    func testTransfersDoNotCountAndCannotSettleAnExpense() async throws {
      let transfer = SyntheticForecast.Actual(
        id: UUID(),
        entry: .init(
          amount: try Money(minorUnits: 500_000, currencyCode: "VND"), direction: .outflow,
          meaning: .internalTransfer, amountConfirmed: true, directionConfirmed: true,
          meaningConfirmed: true), settledOccurrence: nil, sources: [.init(id: UUID(), version: 1)])
      let result = try calculate(
        actual: [transfer, expense(120_000, "VND")], remaining: [], coverageComplete: true)
      XCTAssertEqual(result["VND"]?.actualMinorUnits, 120_000)
      let incorrectMatch = SyntheticForecast.Actual(
        id: transfer.id, entry: transfer.entry, settledOccurrence: UUID(),
        sources: transfer.sources)
      XCTAssertThrowsError(
        try calculate(
          actual: [incorrectMatch], remaining: [], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .invalidSelection)
      }
    }

    func testExplicitSelectionCountsOnlyOneAlternative() async throws {
      let first = try candidate(100, "VND")
      let second = try candidate(200, "VND")
      let result = try calculate(
        actual: [],
        remaining: [
          .init(
            occurrence: UUID(), currencyCode: "VND", candidates: [first, second],
            selectedCandidate: second.id)
        ], coverageComplete: true)
      XCTAssertEqual(result["VND"]?.remaining.count, 1)
      XCTAssertEqual(result["VND"]?.knownRemainingMinorUnits, 200)
      XCTAssertEqual(result["VND"]?.totalMinorUnits, 200)
    }

    func testDuplicateIdentifiersInvalidSelectionAndMissingSourceFailClosed() async throws {
      let record = try expense(100, "VND")
      XCTAssertThrowsError(
        try calculate(
          actual: [record, record], remaining: [], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .duplicateID)
      }
      let candidate = try candidate(30, "VND")
      XCTAssertThrowsError(
        try calculate(
          actual: [],
          remaining: [
            .init(
              occurrence: UUID(), currencyCode: "VND", candidates: [candidate],
              selectedCandidate: UUID())
          ], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .invalidSelection)
      }
      let unsourced = SyntheticForecast.Actual(
        id: UUID(), entry: record.entry, settledOccurrence: nil, sources: [])
      XCTAssertThrowsError(
        try calculate(
          actual: [unsourced], remaining: [], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .missingSource)
      }
      let invalidVersion = SyntheticForecast.Actual(
        id: UUID(), entry: record.entry, settledOccurrence: nil,
        sources: [.init(id: UUID(), version: 0)])
      XCTAssertThrowsError(
        try calculate(
          actual: [invalidVersion], remaining: [], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .invalidSourceVersion)
      }
    }

    func testOverflowAndCurrencyMismatchFailClosed() async throws {
      XCTAssertThrowsError(
        try calculate(
          actual: [expense(.max, "VND"), expense(1, "VND")], remaining: [], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .overflow)
      }
      let wrongCurrency = try candidate(10, "USD")
      XCTAssertThrowsError(
        try calculate(
          actual: [],
          remaining: [
            .init(
              occurrence: UUID(), currencyCode: "VND", candidates: [wrongCurrency],
              selectedCandidate: wrongCurrency.id)
          ], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .currencyMismatch)
      }
      let addition = try candidate(1, "VND")
      XCTAssertThrowsError(
        try calculate(
          actual: [expense(.max, "VND")],
          remaining: [
            .init(
              occurrence: UUID(), currencyCode: "VND", candidates: [addition],
              selectedCandidate: addition.id)
          ], coverageComplete: true)
      ) {
        XCTAssertEqual($0 as? SyntheticForecast.Error, .overflow)
      }
    }

  }
#endif
