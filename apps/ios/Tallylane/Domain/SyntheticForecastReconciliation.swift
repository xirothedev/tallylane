#if DEBUG
  import Foundation

  /// Synthetic arithmetic for explicitly confirmed allocations.
  ///
  /// This does not validate sources, infer matches, or produce a complete forecast.
  enum SyntheticForecastReconciliation {
    enum Error: Swift.Error, Equatable {
      case duplicateID, invalidAmount, invalidDate, unknownOccurrence, currencyMismatch,
        overallocatedPayment, overflow
    }

    struct Occurrence {
      let id: UUID
      let estimate: Money
    }

    struct Allocation {
      let occurrence: UUID
      let minorUnits: Int64
    }

    struct Payment {
      let id: UUID
      let amount: Money
      let occurredAt: Date
      /// Allocations are supplied only after explicit confirmation.
      let allocations: [Allocation]
    }

    struct OccurrenceResult: Equatable {
      let paidMinorUnits: Int64
      let remainingMinorUnits: Int64
      let excessMinorUnits: Int64
    }

    struct Result {
      let occurrences: [UUID: OccurrenceResult]
      /// A partly allocated payment may require review before a forecast is complete.
      let partlyAllocatedPayments: [UUID]
    }

    static func reconcile(
      occurrences: [Occurrence], payments: [Payment], asOf: Date
    ) throws -> Result {
      guard asOf.timeIntervalSinceReferenceDate.isFinite else { throw Error.invalidDate }
      guard Set(occurrences.map(\.id)).count == occurrences.count,
        Set(payments.map(\.id)).count == payments.count
      else { throw Error.duplicateID }

      var plans: [UUID: Occurrence] = [:]
      for item in occurrences {
        guard item.estimate.minorUnits >= 0 else { throw Error.invalidAmount }
        plans[item.id] = item
      }

      var paid: [UUID: Int64] = [:]
      var partlyAllocated: [UUID] = []
      for payment in payments {
        try apply(payment, asOf: asOf, plans: plans, paid: &paid, partlyAllocated: &partlyAllocated)
      }

      var results: [UUID: OccurrenceResult] = [:]
      for occurrence in occurrences {
        let value = paid[occurrence.id, default: 0]
        let estimate = occurrence.estimate.minorUnits
        results[occurrence.id] = OccurrenceResult(
          paidMinorUnits: value, remainingMinorUnits: max(estimate - min(value, estimate), 0),
          excessMinorUnits: value > estimate ? value - estimate : 0)
      }
      return Result(occurrences: results, partlyAllocatedPayments: partlyAllocated)
    }

    private static func apply(
      _ payment: Payment, asOf: Date, plans: [UUID: Occurrence], paid: inout [UUID: Int64],
      partlyAllocated: inout [UUID]
    ) throws {
      guard payment.amount.minorUnits > 0 else { throw Error.invalidAmount }
      guard payment.occurredAt.timeIntervalSinceReferenceDate.isFinite, payment.occurredAt <= asOf
      else { throw Error.invalidDate }
      guard Set(payment.allocations.map(\.occurrence)).count == payment.allocations.count else {
        throw Error.duplicateID
      }
      var allocated: Int64 = 0
      for part in payment.allocations {
        try apply(part, payment: payment, plans: plans, paid: &paid, allocated: &allocated)
      }
      guard allocated <= payment.amount.minorUnits else { throw Error.overallocatedPayment }
      if !payment.allocations.isEmpty && allocated < payment.amount.minorUnits {
        partlyAllocated.append(payment.id)
      }
    }

    private static func apply(
      _ part: Allocation, payment: Payment, plans: [UUID: Occurrence], paid: inout [UUID: Int64],
      allocated: inout Int64
    ) throws {
      guard part.minorUnits > 0 else { throw Error.invalidAmount }
      guard let occurrence = plans[part.occurrence] else { throw Error.unknownOccurrence }
      guard occurrence.estimate.currencyCode == payment.amount.currencyCode else {
        throw Error.currencyMismatch
      }
      let (nextAllocated, allocationOverflow) = allocated.addingReportingOverflow(part.minorUnits)
      guard !allocationOverflow else { throw Error.overflow }
      allocated = nextAllocated
      let (nextPaid, paymentOverflow) = (paid[part.occurrence] ?? 0)
        .addingReportingOverflow(part.minorUnits)
      guard !paymentOverflow else { throw Error.overflow }
      paid[part.occurrence] = nextPaid
    }
  }
#endif
