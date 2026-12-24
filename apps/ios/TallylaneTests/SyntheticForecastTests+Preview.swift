#if DEBUG && canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticForecastTests {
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

  }
#endif
