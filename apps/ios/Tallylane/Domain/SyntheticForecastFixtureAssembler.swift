#if DEBUG
  import Foundation

  /// Synthetic integration experiment.
  ///
  /// Callers supply explicit, already confirmed allocations and attest that the provided
  /// occurrences belong to the period. It is not an authoritative source for production data or
  /// approvals.
  enum SyntheticForecastFixtureAssembler {
    enum Error: Swift.Error, Equatable {
      case duplicateID, conflictingSourceState, invalidPayment
    }

    struct ApprovedEstimate {
      let occurrence: UUID
      let candidate: UUID
      let sources: [SyntheticForecast.Source]
    }

    /// Fixture evidence only: the caller still supplies source states and must obtain these values
    /// from an authoritative record before production use.
    struct AllocationDecision {
      let source: SyntheticForecast.Source
      let payment: SyntheticForecast.Source
      let estimates: [ApprovedEstimate]
      let allocations: [SyntheticForecastReconciliation.Allocation]
    }

    struct ConfirmedPayment {
      let source: SyntheticForecast.Source
      let decision: AllocationDecision
    }

    struct Result {
      let currencies: [String: SyntheticForecast.CurrencyResult]
      let unresolvedOccurrences: [UUID]
      let overpaidOccurrences: [UUID]
      let partlyAllocatedPayments: [UUID]
      let needsReview: Bool
    }

    /// Caller assertions about what the supplied fixture evidence covers.
    struct Completeness {
      /// Every expected occurrence was matched against its candidate.
      let matches: Bool
      /// Every source the period needs is present.
      let coverage: Bool
    }

    static func calculate(
      inputs: LedgerRepository.SyntheticForecastLedgerInputs,
      remaining: [SyntheticForecast.Remaining], payments: [ConfirmedPayment],
      otherSourceStates: [SyntheticForecast.Source: SyntheticForecast.SourceState],
      completeness: Completeness
    ) throws -> Result {
      try validateUniqueIDs(remaining: remaining, payments: payments)
      let states = try mergedStates(inputs: inputs, otherSourceStates: otherSourceStates)
      let currentIDs = states.compactMap { $0.value == .current ? $0.key.id : nil }
      guard Set(currentIDs).count == currentIDs.count else {
        return try incomplete(inputs: inputs, remaining: remaining)
      }
      guard !inputs.needsReview, completeness.matches else {
        return try incomplete(inputs: inputs, remaining: remaining)
      }
      let selected: [UUID: SyntheticForecast.Candidate]
      let occurrences: [SyntheticForecastReconciliation.Occurrence]
      switch try selectCandidates(remaining: remaining, states: states) {
      case .incomplete:
        return try incomplete(inputs: inputs, remaining: remaining)
      case .ready(let chosen, let items):
        selected = chosen
        occurrences = items
      }
      let reconciled: PaymentPass
      switch try reconcilePayments(
        payments, inputs: inputs, states: states, selected: selected)
      {
      case .incomplete:
        return try incomplete(inputs: inputs, remaining: remaining)
      case .ready(let pass):
        reconciled = pass
      }
      let reconciliation = try SyntheticForecastReconciliation.reconcile(
        occurrences: occurrences, payments: reconciled.payments, asOf: inputs.period.asOf)
      let adjusted = try adjustRemaining(
        remaining, selected: selected, reconciliation: reconciliation,
        paymentSources: reconciled.paymentSources)
      return try finish(
        FinishInput(
          inputs: inputs, states: states, completeness: completeness, adjusted: adjusted.remaining,
          overpaid: adjusted.overpaid, reconciliation: reconciliation))
    }

    private enum Selection {
      case incomplete
      case ready(
        [UUID: SyntheticForecast.Candidate], [SyntheticForecastReconciliation.Occurrence])
    }

    private enum PaymentOutcome {
      case incomplete
      case ready(PaymentPass)
    }

    private struct PaymentPass {
      let payments: [SyntheticForecastReconciliation.Payment]
      let paymentSources: [UUID: [SyntheticForecast.Source]]
    }

    private struct Adjustment {
      let remaining: [SyntheticForecast.Remaining]
      let overpaid: [UUID]
    }

    private static func validateUniqueIDs(
      remaining: [SyntheticForecast.Remaining], payments: [ConfirmedPayment]
    ) throws {
      guard Set(remaining.map(\.occurrence)).count == remaining.count,
        Set(payments.map(\.source.id)).count == payments.count,
        Set(payments.map(\.decision.source.id)).count == payments.count
      else { throw Error.duplicateID }
    }

    private static func mergedStates(
      inputs: LedgerRepository.SyntheticForecastLedgerInputs,
      otherSourceStates: [SyntheticForecast.Source: SyntheticForecast.SourceState]
    ) throws -> [SyntheticForecast.Source: SyntheticForecast.SourceState] {
      var states = inputs.snapshot.states
      for (source, state) in otherSourceStates {
        if let current = states[source], current != state { throw Error.conflictingSourceState }
        states[source] = state
      }
      return states
    }

    private static func incomplete(
      inputs: LedgerRepository.SyntheticForecastLedgerInputs,
      remaining: [SyntheticForecast.Remaining]
    ) throws -> Result {
      try Result(
        currencies: inputs.calculateActuals(), unresolvedOccurrences: remaining.map(\.occurrence),
        overpaidOccurrences: [], partlyAllocatedPayments: [], needsReview: true)
    }

    private static func selectCandidates(
      remaining: [SyntheticForecast.Remaining],
      states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
    ) throws -> Selection {
      var selected: [UUID: SyntheticForecast.Candidate] = [:]
      var occurrences: [SyntheticForecastReconciliation.Occurrence] = []
      for item in remaining {
        guard let id = item.selectedCandidate,
          let candidate = item.candidates.first(where: { $0.id == id }),
          !candidate.sources.isEmpty,
          candidate.sources.allSatisfy({ $0.version > 0 && states[$0] == .current })
        else { return .incomplete }
        guard candidate.amount.currencyCode == item.currencyCode else {
          throw SyntheticForecast.Error.currencyMismatch
        }
        selected[item.occurrence] = candidate
        occurrences.append(.init(id: item.occurrence, estimate: candidate.amount))
      }
      guard Set(selected.values.map(\.id)).count == selected.count else { throw Error.duplicateID }
      return .ready(selected, occurrences)
    }

    private static func reconcilePayments(
      _ payments: [ConfirmedPayment], inputs: LedgerRepository.SyntheticForecastLedgerInputs,
      states: [SyntheticForecast.Source: SyntheticForecast.SourceState],
      selected: [UUID: SyntheticForecast.Candidate]
    ) throws -> PaymentOutcome {
      var reconciledPayments: [SyntheticForecastReconciliation.Payment] = []
      var paymentSources: [UUID: [SyntheticForecast.Source]] = [:]
      for payment in payments {
        let decision = payment.decision
        guard
          decisionMatches(
            decision, payment: payment, inputs: inputs, states: states,
            selected: selected)
        else { return .incomplete }
        guard inputs.snapshot.states[payment.source] == .current,
          let value = inputs.snapshot.currentValues[payment.source]
        else { return .incomplete }
        guard value.amountConfirmed, value.directionConfirmed, value.meaningConfirmed,
          value.direction == .outflow, value.meaning == .expense,
          value.minorUnits > 0, !decision.allocations.isEmpty
        else { throw Error.invalidPayment }
        reconciledPayments.append(
          .init(
            id: payment.source.id,
            amount: try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode),
            occurredAt: value.occurredAt, allocations: decision.allocations))
        for allocation in decision.allocations {
          paymentSources[allocation.occurrence, default: []].append(payment.source)
          paymentSources[allocation.occurrence, default: []].append(decision.source)
        }
      }
      return .ready(PaymentPass(payments: reconciledPayments, paymentSources: paymentSources))
    }

    private static func decisionMatches(
      _ decision: AllocationDecision, payment: ConfirmedPayment,
      inputs: LedgerRepository.SyntheticForecastLedgerInputs,
      states: [SyntheticForecast.Source: SyntheticForecast.SourceState],
      selected: [UUID: SyntheticForecast.Candidate]
    ) -> Bool {
      decision.source.version > 0 && states[decision.source] == .current
        && decision.payment == payment.source
        && !inputs.snapshot.states.keys.contains(where: { $0.id == decision.source.id })
        && !selected.values.contains(where: { candidate in
          candidate.sources.contains(where: { $0.id == decision.source.id })
        })
        && Set(decision.estimates.map(\.occurrence)).count == decision.estimates.count
        && Set(decision.allocations.map(\.occurrence)) == Set(decision.estimates.map(\.occurrence))
        && decision.estimates.allSatisfy({ approved in
          guard let current = selected[approved.occurrence] else { return false }
          return approved.candidate == current.id
            && Set(approved.sources) == Set(current.sources)
        })
    }

    private static func adjustRemaining(
      _ remaining: [SyntheticForecast.Remaining],
      selected: [UUID: SyntheticForecast.Candidate],
      reconciliation: SyntheticForecastReconciliation.Result,
      paymentSources: [UUID: [SyntheticForecast.Source]]
    ) throws -> Adjustment {
      var adjusted: [SyntheticForecast.Remaining] = []
      var overpaid: [UUID] = []
      for item in remaining {
        guard let candidate = selected[item.occurrence],
          let result = reconciliation.occurrences[item.occurrence]
        else { throw Error.invalidPayment }
        if result.excessMinorUnits > 0 { overpaid.append(item.occurrence) }
        var sources = candidate.sources
        for source in paymentSources[item.occurrence, default: []] where !sources.contains(source) {
          sources.append(source)
        }
        let adjustedCandidate = SyntheticForecast.Candidate(
          id: candidate.id,
          amount: try Money(
            minorUnits: result.remainingMinorUnits, currencyCode: item.currencyCode),
          sources: sources, assumptions: candidate.assumptions)
        adjusted.append(
          .init(
            occurrence: item.occurrence, currencyCode: item.currencyCode,
            candidates: [adjustedCandidate], selectedCandidate: adjustedCandidate.id))
      }
      return Adjustment(remaining: adjusted, overpaid: overpaid)
    }

    private struct FinishInput {
      let inputs: LedgerRepository.SyntheticForecastLedgerInputs
      let states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
      let completeness: Completeness
      let adjusted: [SyntheticForecast.Remaining]
      let overpaid: [UUID]
      let reconciliation: SyntheticForecastReconciliation.Result
    }

    private static func finish(_ input: FinishInput) throws -> Result {
      let review =
        !input.overpaid.isEmpty || !input.reconciliation.partlyAllocatedPayments.isEmpty
      let figures = try SyntheticForecast.calculate(
        actual: input.inputs.actual, remaining: input.adjusted,
        coverageComplete: input.completeness.coverage && !review, sourceStates: input.states)
      let inputReview = figures.values.contains {
        !$0.transactionsNeedingReview.isEmpty || !$0.unresolvedOccurrences.isEmpty
          || !$0.sourceIssues.isEmpty
      }
      return Result(
        currencies: figures, unresolvedOccurrences: [], overpaidOccurrences: input.overpaid,
        partlyAllocatedPayments: input.reconciliation.partlyAllocatedPayments,
        needsReview: review || inputReview || !input.completeness.coverage)
    }
  }
#endif
