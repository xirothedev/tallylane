#if canImport(Tallylane)
  import Foundation
  import SQLite3
  import XCTest
  @testable import Tallylane

  @MainActor
  final class LedgerRepositoryTests: XCTestCase {
    #if DEBUG
      func testSyntheticForecastLedgerSnapshotTracksVersionsAndDeletion() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let id = UUID()
        let deletedID = UUID()
        try store.create(id: id, value: sample(amount: 100))
        try store.create(id: deletedID, value: sample(amount: 40))
        let old = SyntheticForecast.Source(id: id, version: 1)
        let deleted = SyntheticForecast.Source(id: deletedID, version: 1)
        let missing = SyntheticForecast.Source(id: UUID(), version: 1)
        let invalid = SyntheticForecast.Source(id: id, version: 0)

        let before = try store.syntheticForecastLedgerSnapshot(
          sources: [old, deleted, missing, invalid])
        XCTAssertEqual(before.states[old], .current)
        XCTAssertEqual(before.currentValues[old]?.minorUnits, 100)
        XCTAssertEqual(before.states[deleted], .current)
        XCTAssertEqual(before.states[missing], .missing)
        XCTAssertEqual(before.states[invalid], .missing)

        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 200), origin: "manual",
          at: Date(timeIntervalSince1970: 10))
        try store.delete(id: deletedID, expectedVersion: 1, removeHistory: true)
        let current = SyntheticForecast.Source(id: id, version: 2)
        let future = SyntheticForecast.Source(id: id, version: 3)
        let after = try store.syntheticForecastLedgerSnapshot(
          sources: [old, current, future, deleted, missing])
        XCTAssertEqual(before.states[old], .current)
        XCTAssertEqual(before.currentValues[old]?.minorUnits, 100)
        XCTAssertEqual(after.states[old], .stale)
        XCTAssertNil(after.currentValues[old])
        XCTAssertEqual(after.states[current], .current)
        XCTAssertEqual(after.currentValues[current]?.minorUnits, 200)
        XCTAssertEqual(after.states[future], .missing)
        XCTAssertEqual(after.states[deleted], .deleted)
        XCTAssertNil(after.currentValues[deleted])
        XCTAssertEqual(after.states[missing], .missing)

        let oldValue = try XCTUnwrap(before.currentValues[old])
        let oldActual = SyntheticForecast.Actual(
          id: id,
          entry: .init(
            amount: try Money(minorUnits: oldValue.minorUnits, currencyCode: oldValue.currencyCode),
            direction: .outflow, meaning: .expense, amountConfirmed: true,
            directionConfirmed: true, meaningConfirmed: true),
          settledOccurrence: nil, sources: [old])
        let forecast = try SyntheticForecast.calculate(
          actual: [oldActual], remaining: [], coverageComplete: true, sourceStates: after.states)
        XCTAssertNil(forecast["VND"]?.totalMinorUnits)
        XCTAssertEqual(forecast["VND"]?.actualMinorUnits, 0)
        XCTAssertEqual(forecast["VND"]?.sourceIssues, [.init(source: old, state: .stale)])
      }

      func testSyntheticForecastInputsApplyPeriodAndFlagUnavailableOrFutureSources() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let asOf = Date(timeIntervalSince1970: 1_739_595_600)
        let period = try SyntheticForecastPeriod.current(asOf: asOf)
        let start = UUID()
        let previous = UUID()
        let end = UUID()
        let future = UUID()
        let zero = UUID()
        try store.create(id: start, value: sample(amount: 100, occurredAt: period.start))
        try store.create(
          id: previous, value: sample(amount: 300, occurredAt: period.start.addingTimeInterval(-1)))
        try store.create(id: end, value: sample(amount: 200, occurredAt: period.end))
        try store.create(
          id: future, value: sample(amount: 400, occurredAt: asOf.addingTimeInterval(1)))
        try store.create(id: zero, value: sample(amount: 0, occurredAt: asOf))
        let missing = SyntheticForecast.Source(id: UUID(), version: 1)
        let startSource = SyntheticForecast.Source(id: start, version: 1)
        let futureSource = SyntheticForecast.Source(id: future, version: 1)
        let sources =
          [startSource, startSource]
          + [previous, end, future, zero].map { SyntheticForecast.Source(id: $0, version: 1) }
          + [missing]

        let inputs = try store.syntheticForecastLedgerInputs(sources: sources, period: period)
        XCTAssertEqual(inputs.actual.map(\.id), [start, zero])
        XCTAssertEqual(inputs.unavailableSources, [missing])
        XCTAssertEqual(inputs.futureDatedSources, [futureSource])
        XCTAssertTrue(inputs.needsReview)
        let forecast = try inputs.calculateActuals()
        XCTAssertEqual(forecast["VND"]?.actualMinorUnits, 100)
        XCTAssertEqual(forecast["VND"]?.transactionsNeedingReview, [zero])
        XCTAssertNil(forecast["VND"]?.totalMinorUnits)

        let currentOnly = try store.syntheticForecastLedgerInputs(
          sources: [startSource], period: period)
        XCTAssertFalse(currentOnly.needsReview)
        let actualOnly = try currentOnly.calculateActuals()
        XCTAssertEqual(actualOnly["VND"]?.actualMinorUnits, 100)
        XCTAssertNil(actualOnly["VND"]?.totalMinorUnits)

        let utc = try SyntheticForecastPeriod.current(asOf: asOf, timeZoneIdentifier: "UTC")
        let utcInputs = try store.syntheticForecastLedgerInputs(sources: [startSource], period: utc)
        XCTAssertTrue(utcInputs.actual.isEmpty)
        XCTAssertFalse(utcInputs.needsReview)
      }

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
        let approved = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: occurrence, candidate: candidate.id, sources: candidate.sources)
        let result = try SyntheticForecastFixtureAssembler.calculate(
          inputs: inputs,
          remaining: [
            .init(
              occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
              selectedCandidate: candidate.id)
          ],
          payments: [
            .init(
              source: earlier,
              decision: .init(
                source: firstDecision, payment: earlier, estimates: [approved],
                allocations: [.init(occurrence: occurrence, minorUnits: 100_000)])),
            .init(
              source: current,
              decision: .init(
                source: secondDecision, payment: current, estimates: [approved],
                allocations: [.init(occurrence: occurrence, minorUnits: 400_000)])),
          ],
          otherSourceStates: [
            estimateSource: .current, firstDecision: .current, secondDecision: .current,
          ], completeness: .init(matches: true, coverage: true))
        let vnd = try XCTUnwrap(result.currencies["VND"])
        XCTAssertFalse(result.needsReview)
        XCTAssertEqual(vnd.actualMinorUnits, 400_000)
        XCTAssertEqual(vnd.knownRemainingMinorUnits, 500_000)
        XCTAssertEqual(vnd.totalMinorUnits, 900_000)
        XCTAssertEqual(
          Set(try XCTUnwrap(vnd.remaining.first).sources),
          Set([estimateSource, earlier, current, firstDecision, secondDecision]))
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
        let decision = SyntheticForecast.Source(id: UUID(), version: 1)
        let result = try SyntheticForecastFixtureAssembler.calculate(
          inputs: inputs, remaining: remaining,
          payments: [
            .init(
              source: source,
              decision: .init(
                source: decision, payment: source,
                estimates: [
                  .init(occurrence: occurrence, candidate: candidate.id, sources: [estimateSource])
                ],
                allocations: [.init(occurrence: occurrence, minorUnits: 100)]))
          ],
          otherSourceStates: [estimateSource: .current, decision: .current],
          completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(result.currencies["VND"]?.actualMinorUnits, 20)
        XCTAssertNil(result.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(result.unresolvedOccurrences, [occurrence])
        XCTAssertTrue(result.needsReview)

        let fresh = try store.syntheticForecastLedgerInputs(
          sources: [current], period: SyntheticForecastPeriod.current(asOf: now))
        let unresolved = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fresh, remaining: remaining, payments: [], otherSourceStates: [:],
          completeness: .init(matches: true, coverage: true))
        XCTAssertEqual(unresolved.currencies["VND"]?.actualMinorUnits, 20)
        XCTAssertNil(unresolved.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(unresolved.unresolvedOccurrences, [occurrence])
        XCTAssertTrue(unresolved.needsReview)

        let incompleteMatching = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fresh, remaining: remaining, payments: [],
          otherSourceStates: [estimateSource: .current],
          completeness: .init(matches: false, coverage: true))
        XCTAssertEqual(incompleteMatching.currencies["VND"]?.actualMinorUnits, 20)
        XCTAssertNil(incompleteMatching.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(incompleteMatching.unresolvedOccurrences, [occurrence])
        XCTAssertTrue(incompleteMatching.needsReview)

        let unselected = SyntheticForecast.Remaining(
          occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
          selectedCandidate: nil)
        let noChoice = try SyntheticForecastFixtureAssembler.calculate(
          inputs: fresh, remaining: [unselected], payments: [],
          otherSourceStates: [estimateSource: .current],
          completeness: .init(matches: true, coverage: true))
        XCTAssertNil(noChoice.currencies["VND"]?.totalMinorUnits)
        XCTAssertEqual(noChoice.unresolvedOccurrences, [occurrence])
        XCTAssertThrowsError(
          try SyntheticForecastFixtureAssembler.calculate(
            inputs: fresh, remaining: remaining, payments: [],
            otherSourceStates: [current: .stale],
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

        func calculate(
          source: SyntheticForecast.Source = decisionSource,
          approvedPayment: SyntheticForecast.Source = payment,
          approvedEstimates: [SyntheticForecastFixtureAssembler.ApprovedEstimate] = [approval],
          states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
        ) throws -> SyntheticForecastFixtureAssembler.Result {
          try SyntheticForecastFixtureAssembler.calculate(
            inputs: inputs, remaining: [remaining],
            payments: [
              .init(
                source: payment,
                decision: .init(
                  source: source, payment: approvedPayment, estimates: approvedEstimates,
                  allocations: [allocation]))
            ], otherSourceStates: states, completeness: .init(matches: true, coverage: true))
        }

        let good = try calculate(states: [estimate: .current, decisionSource: .current])
        XCTAssertEqual(good.currencies["VND"]?.totalMinorUnits, 1_000)
        XCTAssertTrue(
          try XCTUnwrap(good.currencies["VND"]?.remaining.first).sources.contains(decisionSource))
        for state in [SyntheticForecast.SourceState.stale, .deleted, .missing] {
          let result = try calculate(states: [estimate: .current, decisionSource: state])
          XCTAssertNil(result.currencies["VND"]?.totalMinorUnits)
          XCTAssertEqual(result.unresolvedOccurrences, [occurrence])
          XCTAssertTrue(result.needsReview)
        }
        let absent = try calculate(states: [estimate: .current])
        XCTAssertNil(absent.currencies["VND"]?.totalMinorUnits)
        let noApproval = try calculate(
          approvedEstimates: [], states: [estimate: .current, decisionSource: .current])
        XCTAssertNil(noApproval.currencies["VND"]?.totalMinorUnits)
        let invalidDecision = SyntheticForecast.Source(id: UUID(), version: 0)
        let invalid = try calculate(
          source: invalidDecision, states: [estimate: .current, invalidDecision: .current])
        XCTAssertNil(invalid.currencies["VND"]?.totalMinorUnits)
        let conflictingRevision = SyntheticForecast.Source(id: decisionSource.id, version: 2)
        let conflicting = try calculate(states: [
          estimate: .current, decisionSource: .current, conflictingRevision: .current,
        ])
        XCTAssertNil(conflicting.currencies["VND"]?.totalMinorUnits)
        let changedPayment = try calculate(
          approvedPayment: .init(id: payment.id, version: 2),
          states: [estimate: .current, decisionSource: .current])
        XCTAssertNil(changedPayment.currencies["VND"]?.totalMinorUnits)
        let changedEstimate = SyntheticForecast.Source(id: estimate.id, version: 2)
        let changedApproval = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: occurrence, candidate: candidate.id, sources: [changedEstimate])
        let staleEvidence = try calculate(
          approvedEstimates: [changedApproval],
          states: [estimate: .current, decisionSource: .current])
        XCTAssertNil(staleEvidence.currencies["VND"]?.totalMinorUnits)
        let changedSelection = SyntheticForecastFixtureAssembler.ApprovedEstimate(
          occurrence: occurrence, candidate: UUID(), sources: [estimate])
        let staleChoice = try calculate(
          approvedEstimates: [changedSelection],
          states: [estimate: .current, decisionSource: .current])
        XCTAssertNil(staleChoice.currencies["VND"]?.totalMinorUnits)
        let collision = try calculate(
          source: payment, states: [estimate: .current])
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

    func testCreateEditAndReopenKeepsOnlyCurrentSpendingAndHistory() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let original = sample(amount: 100)
      let edited = sample(amount: 250)
      do {
        let store = try LedgerRepository(url: url)
        try store.create(id: id, value: original)
        try store.update(
          id: id, expectedVersion: 1, value: edited, origin: "manual",
          at: Date(timeIntervalSince1970: 10))
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, edited)
      XCTAssertEqual(try reopened.totals(), ["VND": 250])
      let revision = try XCTUnwrap(reopened.history(id: id).first)
      XCTAssertEqual(revision.before, original)
      XCTAssertEqual(revision.after, edited)
      XCTAssertEqual(revision.origin, "manual")
      XCTAssertEqual(revision.time, Date(timeIntervalSince1970: 10))
    }

    func testUpdateRejectsInvalidRevisionOriginWithoutMutatingRecord() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 100))
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 300), origin: "   ",
          at: Date(timeIntervalSince1970: 1))
      ) { error in
        XCTAssertEqual(error as? LedgerRepository.RepositoryError, .invalidReview)
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, sample(amount: 100))
      XCTAssertEqual(try reopened.current(id: id)?.version, 1)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
    }

    func testFailedRevisionInsertRollsBackCurrentValue() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 100))
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 300), origin: "",
          at: Date(timeIntervalSince1970: 1)))
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, sample(amount: 100))
      XCTAssertEqual(try reopened.current(id: id)?.version, 1)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
    }

    func testRevisionInsertFailureRollsBackRecordAndReopens() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let original = sample(amount: 100)
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: original)

      // Fault injection is confined to this new synthetic database. The trigger
      // fires at the revision insert, after the current-record update begins.
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      defer { if let db { sqlite3_close(db) } }
      guard let connection = db else { return XCTFail("Could not open synthetic fixture") }
      let trigger = """
        CREATE TRIGGER synthetic_revision_abort BEFORE INSERT ON revisions
        BEGIN SELECT RAISE(ABORT, 'synthetic-revision-insert'); END
        """
      XCTAssertEqual(sqlite3_exec(connection, trigger, nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 300), origin: "manual",
          at: Date(timeIntervalSince1970: 1))
      ) { error in
        XCTAssertTrue(String(describing: error).contains("synthetic-revision-insert"))
      }
      XCTAssertEqual(try store.current(id: id)?.value, original)
      XCTAssertEqual(try store.current(id: id)?.version, 1)
      XCTAssertTrue(try store.history(id: id).isEmpty)
      XCTAssertEqual(try store.totals(), ["VND": 100])

      XCTAssertEqual(
        sqlite3_exec(connection, "DROP TRIGGER synthetic_revision_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      db = nil
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, original)
      XCTAssertEqual(try reopened.current(id: id)?.version, 1)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
      XCTAssertEqual(try reopened.totals(), ["VND": 100])
    }

    func testCorruptRecordPreventsPartialTotalsAfterReopen() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let validID = UUID()
      let corruptID = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: validID, value: sample(amount: 100))
      try store.create(id: corruptID, value: sample(amount: 200))
      XCTAssertEqual(try store.totals(), ["VND": 300])

      // Corrupt only one record in the isolated synthetic database.
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      defer { if let db { sqlite3_close(db) } }
      guard let connection = db else { return XCTFail("Could not open synthetic fixture") }
      let sql = "UPDATE records SET value = x'00' WHERE id = '\(corruptID.uuidString)'"
      XCTAssertEqual(sqlite3_exec(connection, sql, nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_changes(connection), 1)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      db = nil

      XCTAssertThrowsError(try store.totals())
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: validID)?.value, sample(amount: 100))
      XCTAssertThrowsError(try reopened.current(id: corruptID))
      XCTAssertThrowsError(try reopened.totals())
    }

    func testDeleteAndCitationVersions() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let retained = UUID()
      let erased = UUID()
      for id in [retained, erased] {
        try store.create(id: id, value: sample(amount: 1))
        XCTAssertEqual(try store.citationStatus(id: id, version: 1), .current)
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
          at: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleRetained)
        XCTAssertEqual(try store.citationStatus(id: id, version: 3), .missing)
      }
      try store.delete(id: retained, expectedVersion: 2, removeHistory: false)
      try store.delete(id: erased, expectedVersion: 2, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: 1), .deletedRetained)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: 2), .deletedRetained)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: .max), .deletedUnavailable)
      XCTAssertEqual(try reopened.citationStatus(id: erased, version: 2), .deletedUnavailable)
      XCTAssertEqual(try reopened.citationStatus(id: UUID(), version: 1), .missing)
      XCTAssertEqual(try reopened.history(id: retained).count, 1)
      XCTAssertTrue(try reopened.history(id: erased).isEmpty)
      try reopened.eraseHistory(id: retained, target: .deleted)
      XCTAssertTrue(try LedgerRepository(url: url).history(id: retained).isEmpty)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: 1), .deletedUnavailable)
      XCTAssertNil(try reopened.current(id: retained))
      XCTAssertThrowsError(try reopened.create(id: erased, value: sample(amount: 1)))
    }

    func testIndependentStaleWriterCannotReplaceNewerDataOrHistory() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let first = try LedgerRepository(url: url)
      let second = try LedgerRepository(url: url)
      let id = UUID()
      try first.create(id: id, value: sample(amount: 10))
      let firstVersion = try XCTUnwrap(first.current(id: id)?.version)
      let secondVersion = try XCTUnwrap(second.current(id: id)?.version)
      try first.update(
        id: id, expectedVersion: firstVersion, value: sample(amount: 20), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertThrowsError(
        try second.update(
          id: id, expectedVersion: secondVersion, value: sample(amount: 30), origin: "manual",
          at: Date(timeIntervalSince1970: 2))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertThrowsError(
        try second.delete(id: id, expectedVersion: secondVersion, removeHistory: true)
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, sample(amount: 20))
      XCTAssertEqual(try reopened.current(id: id)?.version, 2)
      XCTAssertEqual(try reopened.history(id: id).count, 1)
      XCTAssertEqual(try reopened.totals(), ["VND": 20])
    }

    func testVersionOverflowDoesNotChangeValueOrAppendRevision() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 10))
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(db, "UPDATE records SET version = 9223372036854775807", nil, nil, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: .max, value: sample(amount: 99), origin: "manual",
          at: Date(timeIntervalSince1970: 1))
      ) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
      XCTAssertEqual(try store.current(id: id)?.value, sample(amount: 10))
      XCTAssertEqual(try store.current(id: id)?.version, .max)
      XCTAssertTrue(try store.history(id: id).isEmpty)
    }

    func testErasedHistoricalCitationDoesNotImplySnapshotExists() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 1))
      try store.update(
        id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleRetained)
      try store.eraseHistory(id: id, target: .active(expectedVersion: 2))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleUnavailable)
      XCTAssertEqual(try store.citationStatus(id: id, version: 2), .current)
      XCTAssertEqual(try store.citationStatus(id: id, version: 0), .missing)
      XCTAssertTrue(try store.history(id: id).isEmpty)
      try store.update(
        id: id, expectedVersion: 2, value: sample(amount: 3), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleUnavailable)
      XCTAssertEqual(try store.citationStatus(id: id, version: 2), .staleRetained)
    }

    func testHistoryErasureRejectsStaleActiveAndDeletedTargets() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let first = try LedgerRepository(url: url)
      let second = try LedgerRepository(url: url)
      let id = UUID()
      try first.create(id: id, value: sample(amount: 1))
      try first.update(
        id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      let oldVersion = try XCTUnwrap(second.current(id: id)?.version)
      try first.update(
        id: id, expectedVersion: 2, value: sample(amount: 3), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertThrowsError(
        try second.eraseHistory(id: id, target: .active(expectedVersion: oldVersion))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertThrowsError(try second.eraseHistory(id: id, target: .deleted)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try first.history(id: id).count, 2)
      try first.delete(id: id, expectedVersion: 3, removeHistory: false)
      XCTAssertThrowsError(try second.eraseHistory(id: id, target: .active(expectedVersion: 3))) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try first.history(id: id).count, 2)
      try second.eraseHistory(id: id, target: .deleted)
      XCTAssertTrue(try first.history(id: id).isEmpty)
    }

    func testDistinctIdenticalAndPartialEntriesAndOverflow() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      try store.create(id: UUID(), value: sample(amount: 10))
      try store.create(id: UUID(), value: sample(amount: 10))
      try store.create(id: UUID(), value: sample(amount: 5, code: "USD"))
      try store.create(id: UUID(), value: sample(amount: 20, confirmed: false))
      try store.create(id: UUID(), value: sample(amount: 50, meaning: .internalTransfer))
      XCTAssertEqual(try store.totals(), ["VND": 20, "USD": 5])
      try store.create(id: UUID(), value: sample(amount: .max))
      XCTAssertThrowsError(try store.totals()) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
      XCTAssertThrowsError(try store.create(id: UUID(), value: sample(amount: -1)))
      XCTAssertThrowsError(try store.create(id: UUID(), value: sample(amount: 1, code: "ZZZ")))
    }

    func testFutureSchemaIsRejectedWithoutDestroyingData() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          db,
          "CREATE TABLE sentinel (value TEXT); INSERT INTO sentinel VALUES ('synthetic'); PRAGMA user_version = 42",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      db = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(db, "SELECT value FROM sentinel", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(String(cString: try XCTUnwrap(sqlite3_column_text(statement, 0))), "synthetic")
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }

    #if !DEBUG
      func testReleaseRejectsRepositoryURLBeforeTouchingFiles() async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory
          .appendingPathComponent("ReleaseRepositoryGuard-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: root) }
        let existing = root.appendingPathComponent("existing.sqlite")
        let missing = root.appendingPathComponent("missing.sqlite")

        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(existing.path, &db), SQLITE_OK)
        guard let connection = db else { return XCTFail("Could not create synthetic fixture") }
        XCTAssertEqual(
          sqlite3_exec(
            connection,
            "CREATE TABLE sentinel (value TEXT); INSERT INTO sentinel VALUES ('fixture')",
            nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)

        let original = try Data(contentsOf: existing)
        let namesBefore = try manager.contentsOfDirectory(atPath: root.path).sorted()
        for url in [existing, missing] {
          XCTAssertThrowsError(try LedgerRepository(url: url)) { error in
            XCTAssertEqual(error as? LedgerRepository.RepositoryError, .storageFailure)
          }
        }
        XCTAssertEqual(try Data(contentsOf: existing), original)
        XCTAssertFalse(manager.fileExists(atPath: missing.path))
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: root.path).sorted(), namesBefore)
      }

      func testReleaseRejectsSyntheticStorageWithoutTouchingExistingFiles() async throws {
        let root = FileManager.default.temporaryDirectory
          .appendingPathComponent("ReleaseSyntheticStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let marker = root.appendingPathComponent("synthetic-marker")
        let original = Data("synthetic".utf8)
        try original.write(to: marker)

        XCTAssertThrowsError(try LedgerStorage.applicationSupportRoot())
        XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
        XCTAssertEqual(try Data(contentsOf: marker), original)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(remaining, [marker.lastPathComponent])
      }
    #endif

    #if DEBUG
      func testSyntheticProtectedDirectoryAndSQLiteSidecarsHaveProtectionMetadata() async throws {
        let (_, root) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let store: LedgerRepository
        do {
          store = try LedgerStorage.openSynthetic(in: root)
        } catch {
          let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
          let attributes = try FileManager.default.attributesOfItem(atPath: folder.path)
          guard attributes[.protectionKey] == nil else { throw error }
          XCTAssertFalse(
            FileManager.default.fileExists(
              atPath: folder.appendingPathComponent("ledger.sqlite").path))
          throw XCTSkip(
            "Protection metadata is unavailable; synthetic open failed closed before database creation"
          )
        }
        try store.create(id: UUID(), value: sample(amount: 1))
        let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
        let database = folder.appendingPathComponent("ledger.sqlite")
        XCTAssertEqual(
          try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup,
          false)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(database.path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        XCTAssertEqual(
          sqlite3_exec(
            db,
            "PRAGMA journal_mode=WAL; CREATE TABLE sidecar_fixture (value INTEGER); INSERT INTO sidecar_fixture VALUES (1)",
            nil, nil, nil), SQLITE_OK)
        for url in [
          folder, database, URL(fileURLWithPath: database.path + "-wal"),
          URL(fileURLWithPath: database.path + "-shm"),
        ] {
          let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
          XCTAssertEqual(
            attributes[.protectionKey] as? String,
            FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
          XCTAssertEqual(
            try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, false)
        }
        // The fixture table is intentionally outside the ledger schema. Confirm that
        // schema validation rejects it, then remove it while the WAL remains open.
        XCTAssertThrowsError(try LedgerRepository(url: database)) { error in
          guard case LedgerRepository.RepositoryError.incompatibleSchema = error else {
            return XCTFail("Unexpected error: \(error)")
          }
        }
        XCTAssertEqual(sqlite3_exec(db, "DROP TABLE sidecar_fixture", nil, nil, nil), SQLITE_OK)
        _ = try LedgerStorage.openSynthetic(in: root)
      }
    #endif

    func testProtectedOpenRejectsPreexistingUnprotectedDirectoryWithoutReplacingData() async throws
    {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: false,
        attributes: [.protectionKey: FileProtectionType.none])
      let marker = folder.appendingPathComponent("synthetic-marker")
      try Data("synthetic".utf8).write(to: marker)
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
      XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "synthetic")
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("ledger.sqlite").path))
    }

    func testStorageSelectsFirstDeviceUnlockProtection() async {
      XCTAssertEqual(LedgerStorage.protection, .completeUntilFirstUserAuthentication)
    }

    func testOldProtectionAndExistingDatabaseSidecarsAreNotChanged() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: false,
        attributes: [.protectionKey: FileProtectionType.complete])
      for name in [
        "ledger.sqlite", "ledger.sqlite-wal", "ledger.sqlite-shm", "ledger.sqlite-journal",
      ] {
        try Data("synthetic-\(name)".utf8).write(to: folder.appendingPathComponent(name))
      }
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
      for name in [
        "ledger.sqlite", "ledger.sqlite-wal", "ledger.sqlite-shm", "ledger.sqlite-journal",
      ] {
        XCTAssertEqual(
          try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8),
          "synthetic-\(name)")
      }
    }

    func testProtectedOpenRejectsSymlinkWithoutTouchingTarget() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let target = root.appendingPathComponent("target", isDirectory: true)
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
      let marker = target.appendingPathComponent("synthetic-marker")
      try Data("synthetic".utf8).write(to: marker)
      try FileManager.default.createSymbolicLink(
        at: root.appendingPathComponent("TallylaneLedger"), withDestinationURL: target)
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
      XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "synthetic")
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: target.appendingPathComponent("ledger.sqlite").path))
    }

    func testProtectedOpenRejectsSymlinkRoot() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let target = root.appendingPathComponent("target", isDirectory: true)
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
      let link = root.appendingPathComponent("link")
      try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: link))
      XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    func testProtectedOpenRejectsMissingRoot() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      XCTAssertThrowsError(
        try LedgerStorage.openSynthetic(in: root.appendingPathComponent("missing")))
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: root.appendingPathComponent("missing").path))
    }

    private func sample(
      amount: Int64, code: String = "VND", confirmed: Bool = true,
      meaning: LedgerValue.Meaning = .expense, occurredAt: Date = Date(timeIntervalSince1970: 3)
    ) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: code, direction: .outflow,
        meaning: meaning, amountConfirmed: confirmed, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "account-synthetic", accountConfirmed: true,
        sourceID: "manual-synthetic", sourceConfirmed: true,
        occurredAt: occurredAt)
    }

    private func temporaryStore() throws -> (URL, URL) {
      #if DEBUG
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (directory.appendingPathComponent("ledger.sqlite"), directory)
      #else
        throw XCTSkip("Synthetic URL repository is unavailable in Release")
      #endif
    }
  }
#endif
