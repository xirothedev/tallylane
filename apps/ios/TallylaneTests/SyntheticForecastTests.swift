#if DEBUG && canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticForecastTests: XCTestCase {
    func testForecastMonthUsesExplicitTimeZoneAndHalfOpenBoundaries() async throws {
      let asOf = Date(timeIntervalSince1970: 1_738_368_000)
      let vietnam = try SyntheticForecastPeriod.current(asOf: asOf)
      XCTAssertEqual(vietnam.timeZoneIdentifier, "Asia/Ho_Chi_Minh")
      XCTAssertEqual(vietnam.start, Date(timeIntervalSince1970: 1_738_342_800))
      XCTAssertEqual(vietnam.end, Date(timeIntervalSince1970: 1_740_762_000))
      XCTAssertTrue(vietnam.contains(vietnam.start))
      XCTAssertTrue(vietnam.contains(vietnam.end.addingTimeInterval(-0.001)))
      XCTAssertFalse(vietnam.contains(vietnam.start.addingTimeInterval(-0.001)))
      XCTAssertFalse(vietnam.contains(vietnam.end))

      let losAngeles = try SyntheticForecastPeriod.current(
        asOf: asOf, timeZoneIdentifier: "America/Los_Angeles")
      XCTAssertNotEqual(vietnam.start, losAngeles.start)
      XCTAssertEqual(vietnam, try SyntheticForecastPeriod.current(asOf: asOf))
    }

    func testForecastMonthHandlesLeapYearAndDaylightSavingTransition() async throws {
      let february = try SyntheticForecastPeriod.current(
        asOf: Date(timeIntervalSince1970: 1_708_000_000),
        timeZoneIdentifier: "America/New_York")
      XCTAssertEqual(february.start, Date(timeIntervalSince1970: 1_706_763_600))
      XCTAssertEqual(february.end, Date(timeIntervalSince1970: 1_709_269_200))

      let march = try SyntheticForecastPeriod.current(
        asOf: Date(timeIntervalSince1970: 1_710_000_000),
        timeZoneIdentifier: "America/Los_Angeles")
      XCTAssertEqual(march.start, Date(timeIntervalSince1970: 1_709_280_000))
      XCTAssertEqual(march.end, Date(timeIntervalSince1970: 1_711_954_800))
    }

    func testOneInstantFallsInDifferentMonthsAcrossTimeZones() async throws {
      let asOf = Date(timeIntervalSince1970: 1_740_789_000)
      let utc = try SyntheticForecastPeriod.current(asOf: asOf, timeZoneIdentifier: "UTC")
      let losAngeles = try SyntheticForecastPeriod.current(
        asOf: asOf, timeZoneIdentifier: "America/Los_Angeles")
      let kiritimati = try SyntheticForecastPeriod.current(
        asOf: asOf, timeZoneIdentifier: "Pacific/Kiritimati")
      var utcCalendar = Calendar(identifier: .gregorian)
      utcCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
      var losAngelesCalendar = Calendar(identifier: .gregorian)
      losAngelesCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
      var kiritimatiCalendar = Calendar(identifier: .gregorian)
      kiritimatiCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
      XCTAssertEqual(utcCalendar.component(.month, from: asOf), 3)
      XCTAssertEqual(losAngelesCalendar.component(.month, from: asOf), 2)
      XCTAssertEqual(kiritimatiCalendar.component(.month, from: asOf), 3)
      XCTAssertNotEqual(utc.start, losAngeles.start)
      XCTAssertNotEqual(utc.end, losAngeles.end)
      XCTAssertTrue(utc.contains(asOf))
      XCTAssertTrue(losAngeles.contains(asOf))
      XCTAssertTrue(kiritimati.contains(asOf))
    }

    func testForecastMonthRejectsInvalidDateAndTimeZone() async throws {
      XCTAssertThrowsError(
        try SyntheticForecastPeriod.current(asOf: Date(timeIntervalSince1970: .nan))
      ) {
        XCTAssertEqual($0 as? SyntheticForecastPeriod.Error, .invalidDate)
      }
      XCTAssertThrowsError(
        try SyntheticForecastPeriod.current(
          asOf: Date(timeIntervalSince1970: 0), timeZoneIdentifier: "Invalid/Nowhere")
      ) {
        XCTAssertEqual($0 as? SyntheticForecastPeriod.Error, .invalidTimeZone)
      }
    }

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

    func testStaleActualIsExcludedAndDoesNotSilentlySettleOccurrence() async throws {
      let occurrence = UUID()
      let stalePayment = try expense(100, "VND", settled: occurrence)
      let currentExpense = try expense(20, "VND")
      let estimate = try candidate(100, "VND")
      let result = try calculate(
        actual: [stalePayment, currentExpense],
        remaining: [
          .init(
            occurrence: occurrence, currencyCode: "VND", candidates: [estimate],
            selectedCandidate: estimate.id)
        ], coverageComplete: true, overrides: [stalePayment.sources[0]: .stale])
      let vnd = try XCTUnwrap(result["VND"])
      XCTAssertEqual(vnd.actualMinorUnits, 20)
      XCTAssertEqual(vnd.knownRemainingMinorUnits, 0)
      XCTAssertEqual(vnd.unresolvedOccurrences, [occurrence])
      XCTAssertEqual(vnd.sourceIssues, [.init(source: stalePayment.sources[0], state: .stale)])
      XCTAssertNil(vnd.totalMinorUnits)
    }

    func testMissingOrDeletedSelectedSourceSuppressesOnlyItsCurrencyTotal() async throws {
      let vnd = try candidate(100, "VND")
      let usd = try candidate(200, "USD")
      let vndOccurrence = UUID()
      let items: [SyntheticForecast.Remaining] = [
        .init(
          occurrence: vndOccurrence, currencyCode: "VND", candidates: [vnd],
          selectedCandidate: vnd.id),
        .init(
          occurrence: UUID(), currencyCode: "USD", candidates: [usd], selectedCandidate: usd.id),
      ]
      for state in [SyntheticForecast.SourceState.missing, .deleted, .stale] {
        let result = try calculate(
          actual: [], remaining: items, coverageComplete: true,
          overrides: [vnd.sources[0]: state])
        XCTAssertNil(result["VND"]?.totalMinorUnits)
        XCTAssertEqual(result["VND"]?.knownRemainingMinorUnits, 0)
        XCTAssertEqual(result["VND"]?.unresolvedOccurrences, [vndOccurrence])
        XCTAssertEqual(result["VND"]?.sourceIssues, [.init(source: vnd.sources[0], state: state)])
        XCTAssertEqual(result["USD"]?.totalMinorUnits, 200)
      }
    }

    func testUnregisteredSourceDefaultsToMissingAndUnselectedAlternativeIsNotUsed() async throws {
      let current = try candidate(100, "VND")
      let alternative = try candidate(200, "VND")
      let item = SyntheticForecast.Remaining(
        occurrence: UUID(), currencyCode: "VND", candidates: [current, alternative],
        selectedCandidate: current.id)
      let selectedCurrent = try calculate(
        actual: [], remaining: [item], coverageComplete: true,
        overrides: [alternative.sources[0]: .deleted])
      XCTAssertEqual(selectedCurrent["VND"]?.totalMinorUnits, 100)
      XCTAssertEqual(selectedCurrent["VND"]?.sourceIssues, [])

      let absent = try SyntheticForecast.calculate(
        actual: [], remaining: [item], coverageComplete: true, sourceStates: [:])
      XCTAssertNil(absent["VND"]?.totalMinorUnits)
      XCTAssertEqual(
        absent["VND"]?.sourceIssues, [.init(source: current.sources[0], state: .missing)])
    }

    func testPreviewComparisonDetectsEqualTotalWithChangedComponents() async throws {
      let period = try SyntheticForecastPeriod.current(
        asOf: Date(timeIntervalSince1970: 1_739_595_600))
      let old = SyntheticForecastPreviewState(
        period: period,
        result: VNDFixture(actual: 400_000, remaining: 600_000, total: 1_000_000).result())
      let new = SyntheticForecastPreviewState(
        period: period,
        result: VNDFixture(actual: 500_000, remaining: 500_000, total: 1_000_000).result())
      XCTAssertEqual(old.totalMinorUnits, new.totalMinorUnits)
      XCTAssertNotEqual(old, new)
    }

    func testPreviewComparisonDetectsIncompleteReviewDetails() async throws {
      let period = try SyntheticForecastPeriod.current(
        asOf: Date(timeIntervalSince1970: 1_739_595_600))
      let old = SyntheticForecastPreviewState(
        period: period,
        result: VNDFixture(actual: 400_000, total: nil, review: [UUID()])
          .result(needsReview: true))
      let new = SyntheticForecastPreviewState(
        period: period,
        result: VNDFixture(actual: 400_000, total: nil, review: [UUID(), UUID()])
          .result(needsReview: true))
      XCTAssertNil(old.totalMinorUnits)
      XCTAssertNil(new.totalMinorUnits)
      XCTAssertNotEqual(old, new)
    }

    func testPreviewComparisonUsesPeriodBoundsNotFormattedMonth() async throws {
      let asOf = Date(timeIntervalSince1970: 1_739_595_600)
      let fixture = VNDFixture(actual: 400_000, remaining: 600_000, total: 1_000_000).result()
      // Both zones display 02/2025 at this instant, but their month bounds differ.
      XCTAssertEqual(
        SyntheticForecastPreviewState.compare(
          from: "Asia/Ho_Chi_Minh", to: "UTC", asOf: asOf, result: { _ in fixture }),
        .changed)
      XCTAssertEqual(
        SyntheticForecastPreviewState.compare(
          from: "UTC", to: "UTC", asOf: asOf, result: { _ in fixture }),
        .unchanged)
    }

    func testPreviewComparisonNeverClaimsUnchangedOnFailure() async throws {
      let asOf = Date(timeIntervalSince1970: 1_739_595_600)
      XCTAssertEqual(
        SyntheticForecastPreviewState.compare(
          from: "Asia/Ho_Chi_Minh", to: "UTC", asOf: asOf, result: { _ in nil }),
        .unavailable)
      XCTAssertEqual(
        SyntheticForecastPreviewState.compare(
          from: "Invalid/Nowhere", to: "UTC", asOf: asOf,
          result: { _ in VNDFixture(total: 1).result() }),
        .unavailable)
      XCTAssertEqual(
        SyntheticForecastPreviewState.compare(
          from: "UTC", to: "UTC", asOf: asOf,
          result: { _ in
            .init(
              currencies: [:], unresolvedOccurrences: [], overpaidOccurrences: [],
              partlyAllocatedPayments: [], needsReview: false)
          }),
        .unavailable)
    }

    private struct VNDFixture {
      var actual: Int64 = 0
      var remaining: Int64 = 0
      var total: Int64? = nil
      var unresolved: [UUID] = []
      var review: [UUID] = []
      var issues: [SyntheticForecast.SourceIssue] = []

      func result(needsReview: Bool? = nil) -> SyntheticForecastFixtureAssembler.Result {
        SyntheticForecastFixtureAssembler.Result(
          currencies: [
            "VND": SyntheticForecast.CurrencyResult(
              actual: [], remaining: [], actualMinorUnits: actual,
              knownRemainingMinorUnits: remaining, totalMinorUnits: total,
              unresolvedOccurrences: unresolved, transactionsNeedingReview: review,
              sourceIssues: issues)
          ],
          unresolvedOccurrences: [], overpaidOccurrences: [], partlyAllocatedPayments: [],
          needsReview: needsReview ?? (total == nil))
      }
    }

    private func calculate(
      actual: [SyntheticForecast.Actual], remaining: [SyntheticForecast.Remaining],
      coverageComplete: Bool,
      overrides: [SyntheticForecast.Source: SyntheticForecast.SourceState] = [:]
    ) throws -> [String: SyntheticForecast.CurrencyResult] {
      var states: [SyntheticForecast.Source: SyntheticForecast.SourceState] = [:]
      for source in actual.flatMap(\.sources)
        + remaining.flatMap({ $0.candidates.flatMap(\.sources) })
      {
        states[source] = .current
      }
      for (source, state) in overrides { states[source] = state }
      return try SyntheticForecast.calculate(
        actual: actual, remaining: remaining, coverageComplete: coverageComplete,
        sourceStates: states)
    }

    private func expense(
      _ amount: Int64, _ code: String, confirmed: Bool = true, settled: UUID? = nil
    ) throws -> SyntheticForecast.Actual {
      .init(
        id: UUID(),
        entry: .init(
          amount: try Money(minorUnits: amount, currencyCode: code), direction: .outflow,
          meaning: .expense, amountConfirmed: confirmed, directionConfirmed: confirmed,
          meaningConfirmed: confirmed), settledOccurrence: settled,
        sources: [.init(id: UUID(), version: 2)])
    }

    private func candidate(_ amount: Int64, _ code: String) throws -> SyntheticForecast.Candidate {
      .init(
        id: UUID(), amount: try Money(minorUnits: amount, currencyCode: code),
        sources: [.init(id: UUID(), version: 3)], assumptions: ["synthetic assumption"])
    }
  }
#endif
