#if DEBUG && canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class SyntheticForecastTests: XCTestCase {
    struct VNDFixture {
      var actual: Int64 = 0
      var remaining: Int64 = 0
      var total: Int64?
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

    func calculate(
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

    func expense(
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

    func candidate(_ amount: Int64, _ code: String) throws -> SyntheticForecast.Candidate {
      .init(
        id: UUID(), amount: try Money(minorUnits: amount, currencyCode: code),
        sources: [.init(id: UUID(), version: 3)], assumptions: ["synthetic assumption"])
    }
  }
#endif
