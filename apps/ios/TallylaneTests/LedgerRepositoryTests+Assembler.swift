#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension LedgerRepositoryTests {
    #if DEBUG
      func testSyntheticForecastAssemblerAccountsForEarlierAndCurrentPartialPayments() async throws
      {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let period = try SyntheticForecastPeriod.current(asOf: now)
        let earlier = SyntheticForecast.Source(id: UUID(), version: 1)
        let current = SyntheticForecast.Source(id: UUID(), version: 1)
        try store.create(
          id: earlier.id,
          value: sample(amount: 100_000, occurredAt: now.addingTimeInterval(-40 * 86_400)))
        try store.create(id: current.id, value: sample(amount: 400_000, occurredAt: now))
        let inputs = try store.syntheticForecastLedgerInputs(
          sources: [earlier, current], period: period)
        let occurrence = UUID()
        let estimateSource = SyntheticForecast.Source(id: UUID(), version: 1)
        let candidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 1_000_000, currencyCode: "VND"),
          sources: [estimateSource], assumptions: ["fixture"])
        let firstDecision = SyntheticForecast.Source(id: UUID(), version: 1)
        let secondDecision = SyntheticForecast.Source(id: UUID(), version: 1)
        let fixture = PartialPaymentFixture(
          inputs: inputs, occurrence: occurrence, candidate: candidate,
          estimateSource: estimateSource, earlier: earlier, current: current,
          firstDecision: firstDecision, secondDecision: secondDecision)
        let result = try partialPaymentAssemblerResult(fixture)
        let vnd = try XCTUnwrap(result.currencies["VND"])
        XCTAssertFalse(result.needsReview)
        XCTAssertEqual(vnd.actualMinorUnits, 400_000)
        XCTAssertEqual(vnd.knownRemainingMinorUnits, 500_000)
        XCTAssertEqual(vnd.totalMinorUnits, 900_000)
        XCTAssertEqual(
          Set(try XCTUnwrap(vnd.remaining.first).sources),
          Set([estimateSource, earlier, current, firstDecision, secondDecision]))
      }

      private struct PartialPaymentFixture {
        let inputs: LedgerRepository.SyntheticForecastLedgerInputs
        let occurrence: UUID
        let candidate: SyntheticForecast.Candidate
        let estimateSource: SyntheticForecast.Source
        let earlier: SyntheticForecast.Source
        let current: SyntheticForecast.Source
        let firstDecision: SyntheticForecast.Source
        let secondDecision: SyntheticForecast.Source
      }

      private func partialPaymentAssemblerResult(
        _ fixture: PartialPaymentFixture
      ) throws -> SyntheticForecastFixtureAssembler.Result {
        let approved = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: fixture.occurrence, candidate: fixture.candidate.id,
          sources: fixture.candidate.sources)
        return try SyntheticForecastFixtureAssembler.calculate(
          inputs: fixture.inputs,
          remaining: [
            .init(
              occurrence: fixture.occurrence, currencyCode: "VND",
              candidates: [fixture.candidate], selectedCandidate: fixture.candidate.id)
          ],
          payments: [
            .init(
              source: fixture.earlier,
              decision: .init(
                source: fixture.firstDecision, payment: fixture.earlier, estimates: [approved],
                allocations: [.init(occurrence: fixture.occurrence, minorUnits: 100_000)])),
            .init(
              source: fixture.current,
              decision: .init(
                source: fixture.secondDecision, payment: fixture.current, estimates: [approved],
                allocations: [.init(occurrence: fixture.occurrence, minorUnits: 400_000)])),
          ],
          otherSourceStates: [
            fixture.estimateSource: .current, fixture.firstDecision: .current,
            fixture.secondDecision: .current,
          ], completeness: .init(matches: true, coverage: true))
      }

      func testSyntheticForecastAssemblerSuppressesTotalForOverpaymentAndPartialAllocation()
        async throws
      {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let source = SyntheticForecast.Source(id: UUID(), version: 1)
        try store.create(id: source.id, value: sample(amount: 1_300, occurredAt: now))
        let inputs = try store.syntheticForecastLedgerInputs(
          sources: [source], period: SyntheticForecastPeriod.current(asOf: now))
        let occurrence = UUID()
        let estimateSource = SyntheticForecast.Source(id: UUID(), version: 1)
        let candidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 1_000, currencyCode: "VND"),
          sources: [estimateSource], assumptions: [])
        let remaining = [
          SyntheticForecast.Remaining(
            occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
            selectedCandidate: candidate.id)
        ]
        let decision = SyntheticForecast.Source(id: UUID(), version: 1)
        let paid = SyntheticForecastFixtureAssembler.ConfirmedPayment(
          source: source,
          decision: .init(
            source: decision, payment: source,
            estimates: [
              .init(occurrence: occurrence, candidate: candidate.id, sources: [estimateSource])
            ],
            allocations: [.init(occurrence: occurrence, minorUnits: 1_200)]))
        let result = try SyntheticForecastFixtureAssembler.calculate(
          inputs: inputs, remaining: remaining, payments: [paid],
          otherSourceStates: [estimateSource: .current, decision: .current],
          completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(result.currencies["VND"]?.actualMinorUnits, 1_300)
        XCTAssertEqual(result.currencies["VND"]?.knownRemainingMinorUnits, 0)
        XCTAssertNil(result.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(result.overpaidOccurrences, [occurrence])
        XCTAssertEqual(result.partlyAllocatedPayments, [source.id])
        XCTAssertTrue(result.needsReview)
        XCTAssertThrowsError(
          try SyntheticForecastFixtureAssembler.calculate(
            inputs: inputs, remaining: remaining, payments: [paid, paid],
            otherSourceStates: [estimateSource: .current, decision: .current],
            completeness: .init(matches: true, coverage: true))
        ) {
          XCTAssertEqual($0 as? SyntheticForecastFixtureAssembler.Error, .duplicateID)
        }
      }

      func testSyntheticForecastAssemblerSplitsOnePaymentWithoutDoubleCounting() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let source = SyntheticForecast.Source(id: UUID(), version: 1)
        try store.create(id: source.id, value: sample(amount: 1_500, occurredAt: now))
        let inputs = try store.syntheticForecastLedgerInputs(
          sources: [source], period: SyntheticForecastPeriod.current(asOf: now))
        let first = UUID()
        let second = UUID()
        let firstSource = SyntheticForecast.Source(id: UUID(), version: 1)
        let secondSource = SyntheticForecast.Source(id: UUID(), version: 1)
        let firstCandidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 1_000, currencyCode: "VND"),
          sources: [firstSource], assumptions: [])
        let secondCandidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 700, currencyCode: "VND"),
          sources: [secondSource], assumptions: [])
        let decision = SyntheticForecast.Source(id: UUID(), version: 1)
        let result = try SyntheticForecastFixtureAssembler.calculate(
          inputs: inputs,
          remaining: [
            .init(
              occurrence: first, currencyCode: "VND", candidates: [firstCandidate],
              selectedCandidate: firstCandidate.id),
            .init(
              occurrence: second, currencyCode: "VND", candidates: [secondCandidate],
              selectedCandidate: secondCandidate.id),
          ],
          payments: [
            .init(
              source: source,
              decision: .init(
                source: decision, payment: source,
                estimates: [
                  .init(occurrence: first, candidate: firstCandidate.id, sources: [firstSource]),
                  .init(occurrence: second, candidate: secondCandidate.id, sources: [secondSource]),
                ],
                allocations: [
                  .init(occurrence: first, minorUnits: 1_000),
                  .init(occurrence: second, minorUnits: 500),
                ]))
          ],
          otherSourceStates: [firstSource: .current, secondSource: .current, decision: .current],
          completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(result.currencies["VND"]?.actualMinorUnits, 1_500)
        XCTAssertEqual(result.currencies["VND"]?.knownRemainingMinorUnits, 200)
        XCTAssertEqual(result.currencies["VND"]?.totalMinorUnits, 1_700)
        XCTAssertFalse(result.needsReview)
      }

    #endif
  }
#endif
