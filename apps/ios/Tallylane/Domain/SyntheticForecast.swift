#if DEBUG
  import Foundation

  /// A synthetic reporting month, independent of the device's current time zone.
  struct SyntheticForecastPeriod: Equatable {
    enum Error: Swift.Error, Equatable {
      case invalidTimeZone, invalidDate, unavailableMonth
    }

    static let defaultTimeZoneIdentifier = "Asia/Ho_Chi_Minh"

    let start: Date
    let end: Date
    let asOf: Date
    let timeZoneIdentifier: String

    private init(start: Date, end: Date, asOf: Date, timeZoneIdentifier: String) {
      self.start = start
      self.end = end
      self.asOf = asOf
      self.timeZoneIdentifier = timeZoneIdentifier
    }

    static func current(
      asOf: Date, timeZoneIdentifier: String = defaultTimeZoneIdentifier
    ) throws -> Self {
      guard asOf.timeIntervalSinceReferenceDate.isFinite else { throw Error.invalidDate }
      guard let timeZone = TimeZone(identifier: timeZoneIdentifier) else {
        throw Error.invalidTimeZone
      }
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = timeZone
      guard let interval = calendar.dateInterval(of: .month, for: asOf),
        interval.start <= asOf, asOf < interval.end
      else { throw Error.unavailableMonth }
      return Self(
        start: interval.start, end: interval.end, asOf: asOf,
        timeZoneIdentifier: timeZoneIdentifier)
    }

    /// Adjacent reporting months are half-open, even though DateInterval is closed.
    func contains(_ date: Date) -> Bool {
      date >= start && date < end
    }
  }

  /// Synthetic-only calculation.
  ///
  /// Callers supply a validated period, source references, confirmed occurrence matches, and any
  /// estimate selection.
  enum SyntheticForecast {
    enum Error: Swift.Error, Equatable {
      case duplicateID, missingSource, invalidSourceVersion, invalidAmount, currencyMismatch,
        invalidSelection, overflow
    }

    /// A synthetic reference, not proof that a source exists or is current.
    struct Source: Hashable {
      let id: UUID
      let version: Int64
    }

    /// Statuses must come from one consistent synthetic source snapshot.
    enum SourceState: Equatable {
      case current, stale, deleted, missing
    }

    struct SourceIssue: Equatable {
      let source: Source
      let state: SourceState
    }

    struct Actual {
      let id: UUID
      let entry: Spending.Entry
      /// Present only when evidence confirms this expense fully settles an occurrence.
      let settledOccurrence: UUID?
      let sources: [Source]
    }

    struct Candidate {
      let id: UUID
      let amount: Money
      let sources: [Source]
      let assumptions: [String]
    }

    struct Remaining {
      let occurrence: UUID
      let currencyCode: String
      let candidates: [Candidate]
      /// Explicitly supplied by the caller; no priority between estimates is inferred.
      let selectedCandidate: UUID?
    }

    struct Component {
      let id: UUID
      let occurrence: UUID?
      let minorUnits: Int64
      let sources: [Source]
      let assumptions: [String]
    }

    struct CurrencyResult {
      let actual: [Component]
      let remaining: [Component]
      let actualMinorUnits: Int64
      let knownRemainingMinorUnits: Int64
      /// Nil when any relevant input is missing or requires review.
      let totalMinorUnits: Int64?
      let unresolvedOccurrences: [UUID]
      let transactionsNeedingReview: [UUID]
      let sourceIssues: [SourceIssue]
    }

    static func calculate(
      actual: [Actual], remaining: [Remaining], coverageComplete: Bool,
      sourceStates: [Source: SourceState]
    ) throws -> [String: CurrencyResult] {
      try validateUniqueness(actual: actual, remaining: remaining)
      var buckets = Buckets()
      for record in actual {
        try ingestActual(record, into: &buckets, sourceStates: sourceStates)
      }
      for item in remaining {
        try ingestRemaining(item, into: &buckets, sourceStates: sourceStates)
      }
      return try assemble(buckets, coverageComplete: coverageComplete)
    }

    private struct Buckets {
      var actualByCurrency: [String: [Component]] = [:]
      var remainingByCurrency: [String: [Component]] = [:]
      var reviewByCurrency: [String: [UUID]] = [:]
      var unresolvedByCurrency: [String: [UUID]] = [:]
      var issuesByCurrency: [String: [SourceIssue]] = [:]
      var settled: [UUID: String] = [:]
      var uncertainSettlements = Set<UUID>()
      var currencies = Set<String>()
    }

    private static func validateUniqueness(actual: [Actual], remaining: [Remaining]) throws {
      guard Set(actual.map(\.id)).count == actual.count,
        Set(remaining.map(\.occurrence)).count == remaining.count,
        Set(remaining.flatMap { $0.candidates.map(\.id) }).count
          == remaining.reduce(0, { $0 + $1.candidates.count })
      else { throw Error.duplicateID }
    }

    private static func ingestActual(
      _ record: Actual, into buckets: inout Buckets, sourceStates: [Source: SourceState]
    ) throws {
      let entry = record.entry
      let code = entry.amount.currencyCode
      buckets.currencies.insert(code)
      try validateSources(record.sources)
      guard entry.amount.minorUnits >= 0 else { throw Error.invalidAmount }
      let issues = sourceIssues(record.sources, in: sourceStates)
      if !issues.isEmpty {
        buckets.issuesByCurrency[code, default: []].append(contentsOf: issues)
        if let occurrence = record.settledOccurrence {
          buckets.uncertainSettlements.insert(occurrence)
        }
        return
      }
      guard entry.amountConfirmed, entry.directionConfirmed, entry.meaningConfirmed else {
        guard record.settledOccurrence == nil else { throw Error.invalidSelection }
        buckets.reviewByCurrency[code, default: []].append(record.id)
        return
      }
      guard entry.direction == .outflow, entry.meaning == .expense else {
        guard record.settledOccurrence == nil else { throw Error.invalidSelection }
        return
      }
      if let occurrence = record.settledOccurrence {
        guard buckets.settled[occurrence] == nil else { throw Error.duplicateID }
        buckets.settled[occurrence] = code
      }
      buckets.actualByCurrency[code, default: []].append(
        Component(
          id: record.id, occurrence: record.settledOccurrence,
          minorUnits: entry.amount.minorUnits, sources: record.sources, assumptions: []))
    }

    private static func ingestRemaining(
      _ item: Remaining, into buckets: inout Buckets, sourceStates: [Source: SourceState]
    ) throws {
      _ = try Money(minorUnits: 0, currencyCode: item.currencyCode)
      buckets.currencies.insert(item.currencyCode)
      try validateCandidates(item)
      if let selected = item.selectedCandidate,
        !item.candidates.contains(where: { $0.id == selected })
      {
        throw Error.invalidSelection
      }
      if buckets.uncertainSettlements.contains(item.occurrence) {
        buckets.unresolvedByCurrency[item.currencyCode, default: []].append(item.occurrence)
        return
      }
      if let paidCurrency = buckets.settled[item.occurrence] {
        guard paidCurrency == item.currencyCode else { throw Error.currencyMismatch }
        return
      }
      guard let selected = item.selectedCandidate,
        let candidate = item.candidates.first(where: { $0.id == selected })
      else {
        buckets.unresolvedByCurrency[item.currencyCode, default: []].append(item.occurrence)
        return
      }
      let issues = sourceIssues(candidate.sources, in: sourceStates)
      if !issues.isEmpty {
        buckets.issuesByCurrency[item.currencyCode, default: []].append(contentsOf: issues)
        buckets.unresolvedByCurrency[item.currencyCode, default: []].append(item.occurrence)
        return
      }
      buckets.remainingByCurrency[item.currencyCode, default: []].append(
        Component(
          id: candidate.id, occurrence: item.occurrence, minorUnits: candidate.amount.minorUnits,
          sources: candidate.sources, assumptions: candidate.assumptions))
    }

    private static func validateCandidates(_ item: Remaining) throws {
      for candidate in item.candidates {
        guard candidate.amount.currencyCode == item.currencyCode else {
          throw Error.currencyMismatch
        }
        guard candidate.amount.minorUnits >= 0 else { throw Error.invalidAmount }
        try validateSources(candidate.sources)
      }
    }

    private static func assemble(
      _ buckets: Buckets, coverageComplete: Bool
    ) throws -> [String: CurrencyResult] {
      var result: [String: CurrencyResult] = [:]
      for code in buckets.currencies {
        let actual = buckets.actualByCurrency[code, default: []]
        let remaining = buckets.remainingByCurrency[code, default: []]
        let actualTotal = try sum(actual)
        let remainingTotal = try sum(remaining)
        let review = buckets.reviewByCurrency[code, default: []]
        let unresolved = buckets.unresolvedByCurrency[code, default: []]
        let issues = buckets.issuesByCurrency[code, default: []]
        let (combined, overflow) = actualTotal.addingReportingOverflow(remainingTotal)
        guard !overflow else { throw Error.overflow }
        result[code] = CurrencyResult(
          actual: actual, remaining: remaining, actualMinorUnits: actualTotal,
          knownRemainingMinorUnits: remainingTotal,
          totalMinorUnits: coverageComplete && review.isEmpty && unresolved.isEmpty
            && issues.isEmpty
            ? combined : nil,
          unresolvedOccurrences: unresolved, transactionsNeedingReview: review,
          sourceIssues: issues)
      }
      return result
    }

    private static func sum(_ components: [Component]) throws -> Int64 {
      var value: Int64 = 0
      for component in components {
        let (next, overflow) = value.addingReportingOverflow(component.minorUnits)
        guard !overflow else { throw Error.overflow }
        value = next
      }
      return value
    }

    private static func validateSources(_ sources: [Source]) throws {
      guard !sources.isEmpty else { throw Error.missingSource }
      guard sources.allSatisfy({ $0.version > 0 }) else { throw Error.invalidSourceVersion }
    }

    private static func sourceIssues(
      _ sources: [Source], in states: [Source: SourceState]
    ) -> [SourceIssue] {
      sources.compactMap { source in
        let state = states[source] ?? .missing
        return state == .current ? nil : SourceIssue(source: source, state: state)
      }
    }
  }
#endif
