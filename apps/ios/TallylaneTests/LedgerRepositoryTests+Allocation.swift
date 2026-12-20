#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension LedgerRepositoryTests {
    #if DEBUG
      func testSyntheticForecastAssemblerFailsClosedForUnresolvedOrStaleSources() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let source = SyntheticForecast.Source(id: UUID(), version: 1)
        let current = SyntheticForecast.Source(id: UUID(), version: 1)
        try store.create(id: source.id, value: sample(amount: 100, occurredAt: now))
        try store.create(id: current.id, value: sample(amount: 20, occurredAt: now))
        try store.update(
          id: source.id, expectedVersion: 1, value: sample(amount: 200, occurredAt: now),
          origin: "manual", at: now)
        let inputs = try store.syntheticForecastLedgerInputs(
          sources: [source, current], period: SyntheticForecastPeriod.current(asOf: now))
        let occurrence = UUID()
        let estimateSource = SyntheticForecast.Source(id: UUID(), version: 1)
        let candidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 100, currencyCode: "VND"),
          sources: [estimateSource], assumptions: [])
        let remaining = [
          SyntheticForecast.Remaining(
            occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
            selectedCandidate: candidate.id)
        ]
        let fixture = FailClosedAssemblerFixture(
          inputs: inputs, remaining: remaining, source: source, current: current,
          occurrence: occurrence, candidate: candidate, estimateSource: estimateSource)
        try assertStalePaymentLeavesOccurrenceUnresolved(fixture)
        let fresh = try store.syntheticForecastLedgerInputs(
          sources: [current], period: SyntheticForecastPeriod.current(asOf: now))
        try assertUnresolvedAssemblerCases(
          FailClosedAssemblerFixture(
            inputs: fresh, remaining: remaining, source: source, current: current,
            occurrence: occurrence, candidate: candidate, estimateSource: estimateSource))
      }

      private struct FailClosedAssemblerFixture {
        let inputs: LedgerRepository.SyntheticForecastLedgerInputs
        let remaining: [SyntheticForecast.Remaining]
        let source: SyntheticForecast.Source
        let current: SyntheticForecast.Source
        let occurrence: UUID
        let candidate: SyntheticForecast.Candidate
        let estimateSource: SyntheticForecast.Source
      }

      private func assertStalePaymentLeavesOccurrenceUnresolved(
        _ fixture: FailClosedAssemblerFixture
      ) throws {
        let decision = SyntheticForecast.Source(id: UUID(), version: 1)
        let result = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fixture.inputs, remaining: fixture.remaining,
          payments: [
            .init(
              source: fixture.source,
              decision: .init(
                source: decision, payment: fixture.source,
                estimates: [
                  .init(
                    occurrence: fixture.occurrence, candidate: fixture.candidate.id,
                    sources: [fixture.estimateSource])
                ],
                allocations: [.init(occurrence: fixture.occurrence, minorUnits: 100)]))
          ],
          otherSourceStates: [fixture.estimateSource: .current, decision: .current],
          completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(result.currencies["VND"]?.actualMinorUnits, 20)
        XCTAssertNil(result.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(result.unresolvedOccurrences, [fixture.occurrence])
        XCTAssertTrue(result.needsReview)
      }

      private func assertUnresolvedAssemblerCases(
        _ fixture: FailClosedAssemblerFixture
      ) throws {
        let unresolved = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fixture.inputs, remaining: fixture.remaining, payments: [],
          otherSourceStates: [:], completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(unresolved.currencies["VND"]?.actualMinorUnits, 20)
        XCTAssertNil(unresolved.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(unresolved.unresolvedOccurrences, [fixture.occurrence])
        XCTAssertTrue(unresolved.needsReview)

        let incompleteMatching = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fixture.inputs, remaining: fixture.remaining, payments: [],
          otherSourceStates: [fixture.estimateSource: .current],
          completeness: .init(matches: false, coverage: true))
        XCTAssertEqual(incompleteMatching.currencies["VND"]?.actualMinorUnits, 20)
        XCTAssertNil(incompleteMatching.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(incompleteMatching.unresolvedOccurrences, [fixture.occurrence])
        XCTAssertTrue(incompleteMatching.needsReview)

        let unselected = SyntheticForecast.Remaining(
          occurrence: fixture.occurrence, currencyCode: "VND", candidates: [fixture.candidate],
          selectedCandidate: nil)
        let noChoice = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fixture.inputs, remaining: [unselected], payments: [],
          otherSourceStates: [fixture.estimateSource: .current],
          completeness: .init(matches: true, coverage: true))
        XCTAssertNil(noChoice.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(noChoice.unresolvedOccurrences, [fixture.occurrence])
        XCTAssertThrowsError(
          try SyntheticForecastFixtureAssembler.calculate(
            inputs: fixture.inputs, remaining: fixture.remaining, payments: [],
            otherSourceStates: [fixture.current: .stale],
            completeness: .init(matches: true, coverage: true))
        ) {
          XCTAssertEqual($0 as? SyntheticForecastFixtureAssembler.Error, .conflictingSourceState)
        }
      }

      func testSyntheticForecastAllocationRequiresCurrentMatchingDecisionEvidence() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let payment = SyntheticForecast.Source(id: UUID(), version: 1)
        try store.create(id: payment.id, value: sample(amount: 400, occurredAt: now))
        let inputs = try store.syntheticForecastLedgerInputs(
          sources: [payment], period: SyntheticForecastPeriod.current(asOf: now))
        let estimate = SyntheticForecast.Source(id: UUID(), version: 1)
        let decisionSource = SyntheticForecast.Source(id: UUID(), version: 1)
        let occurrence = UUID()
        let candidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 1_000, currencyCode: "VND"),
          sources: [estimate], assumptions: [])
        let remaining = SyntheticForecast.Remaining(
          occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
          selectedCandidate: candidate.id)
        let allocation = SyntheticForecastReconciliation.Allocation(
          occurrence: occurrence, minorUnits: 400)
        let approval = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: occurrence, candidate: candidate.id, sources: [estimate])
        let fixture = AllocationDecisionFixture(
          inputs: inputs, remaining: remaining, payment: payment, estimate: estimate,
          decisionSource: decisionSource, occurrence: occurrence, candidate: candidate,
          allocation: allocation, approval: approval)

        try assertCurrentDecisionEvidence(fixture)
        try assertRejectedDecisionEvidence(fixture)
      }

      private struct AllocationDecisionFixture {
        let inputs: LedgerRepository.SyntheticForecastLedgerInputs
        let remaining: SyntheticForecast.Remaining
        let payment: SyntheticForecast.Source
        let estimate: SyntheticForecast.Source
        let decisionSource: SyntheticForecast.Source
        let occurrence: UUID
        let candidate: SyntheticForecast.Candidate
        let allocation: SyntheticForecastReconciliation.Allocation
        let approval: SyntheticForecastFixtureAssembler.ApprovedEstimate
      }

      private func calculateAllocationDecision(
        _ fixture: AllocationDecisionFixture,
        source: SyntheticForecast.Source? = nil,
        approvedPayment: SyntheticForecast.Source? = nil,
        approvedEstimates: [SyntheticForecastFixtureAssembler.ApprovedEstimate]? = nil,
        states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
      ) throws -> SyntheticForecastFixtureAssembler.Result {
        try SyntheticForecastFixtureAssembler.calculate(
          inputs: fixture.inputs, remaining: [fixture.remaining],
          payments: [
            .init(
              source: fixture.payment,
              decision: .init(
                source: source ?? fixture.decisionSource,
                payment: approvedPayment ?? fixture.payment,
                estimates: approvedEstimates ?? [fixture.approval],
                allocations: [fixture.allocation]))
          ], otherSourceStates: states, completeness: .init(matches: true, coverage: true))
      }

      private func assertCurrentDecisionEvidence(_ fixture: AllocationDecisionFixture) throws {
        let good = try calculateAllocationDecision(
          fixture, states: [fixture.estimate: .current, fixture.decisionSource: .current])
        XCTAssertEqual(good.currencies["VND"]?.totalMinorUnits, 1_000)
        XCTAssertTrue(
          try XCTUnwrap(good.currencies["VND"]?.remaining.first).sources.contains(
            fixture.decisionSource))
        for state in [SyntheticForecast.SourceState.stale, .deleted, .missing] {
          let result = try calculateAllocationDecision(
            fixture, states: [fixture.estimate: .current, fixture.decisionSource: state])
          XCTAssertNil(result.currencies["VND"]?.totalMinorUnits)
          XCTAssertEqual(result.unresolvedOccurrences, [fixture.occurrence])
          XCTAssertTrue(result.needsReview)
        }
      }

      private func assertRejectedDecisionEvidence(_ fixture: AllocationDecisionFixture) throws {
        let absent = try calculateAllocationDecision(fixture, states: [fixture.estimate: .current])
        XCTAssertNil(absent.currencies["VND"]?.totalMinorUnits)
        let noApproval = try calculateAllocationDecision(
          fixture, approvedEstimates: [],
          states: [fixture.estimate: .current, fixture.decisionSource: .current])
        XCTAssertNil(noApproval.currencies["VND"]?.totalMinorUnits)
        let invalidDecision = SyntheticForecast.Source(id: UUID(), version: 0)
        let invalid = try calculateAllocationDecision(
          fixture, source: invalidDecision,
          states: [fixture.estimate: .current, invalidDecision: .current])
        XCTAssertNil(invalid.currencies["VND"]?.totalMinorUnits)
        let conflictingRevision = SyntheticForecast.Source(
          id: fixture.decisionSource.id, version: 2)
        let conflicting = try calculateAllocationDecision(
          fixture,
          states: [
            fixture.estimate: .current, fixture.decisionSource: .current,
            conflictingRevision: .current,
          ])
        XCTAssertNil(conflicting.currencies["VND"]?.totalMinorUnits)
        let changedPayment = try calculateAllocationDecision(
          fixture, approvedPayment: .init(id: fixture.payment.id, version: 2),
          states: [fixture.estimate: .current, fixture.decisionSource: .current])
        XCTAssertNil(changedPayment.currencies["VND"]?.totalMinorUnits)
        try assertStaleApprovalEvidence(fixture)
      }

      private func assertStaleApprovalEvidence(_ fixture: AllocationDecisionFixture) throws {
        let changedEstimate = SyntheticForecast.Source(id: fixture.estimate.id, version: 2)
        let changedApproval = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: fixture.occurrence, candidate: fixture.candidate.id,
          sources: [changedEstimate])
        let staleEvidence = try calculateAllocationDecision(
          fixture, approvedEstimates: [changedApproval],
          states: [fixture.estimate: .current, fixture.decisionSource: .current])
        XCTAssertNil(staleEvidence.currencies["VND"]?.totalMinorUnits)
        let changedSelection = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: fixture.occurrence, candidate: UUID(), sources: [fixture.estimate])
        let staleChoice = try calculateAllocationDecision(
          fixture, approvedEstimates: [changedSelection],
          states: [fixture.estimate: .current, fixture.decisionSource: .current])
        XCTAssertNil(staleChoice.currencies["VND"]?.totalMinorUnits)
        let collision = try calculateAllocationDecision(
          fixture, source: fixture.payment, states: [fixture.estimate: .current])
        XCTAssertNil(collision.currencies["VND"]?.totalMinorUnits)
      }

      func testSyntheticForecastAssemblerFlagsUnconfirmedActuals() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let source = SyntheticForecast.Source(id: UUID(), version: 1)
        try store.create(
          id: source.id, value: sample(amount: 100, confirmed: false, occurredAt: now))
        let inputs = try store.syntheticForecastLedgerInputs(
          sources: [source], period: SyntheticForecastPeriod.current(asOf: now))
        let result = try SyntheticForecastFixtureAssembler.calculate(
          inputs: inputs, remaining: [], payments: [], otherSourceStates: [:],
          completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(result.currencies["VND"]?.actualMinorUnits, 0)
        XCTAssertEqual(result.currencies["VND"]?.transactionsNeedingReview, [source.id])
        XCTAssertNil(result.currencies["VND"]?.totalMinorUnits)
        XCTAssertTrue(result.needsReview)
      }
    #endif
  }
#endif
