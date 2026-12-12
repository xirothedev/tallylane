import Foundation

public enum AutomationMissedPolicy: Equatable, Sendable {
  case runOnce
  case skip
}

public enum AutomationLimitPolicy: Equatable, Sendable {
  case wait
  case skip
}

public enum AutomationState: String, Equatable, Sendable {
  case draft, awaitingApproval, active, paused, archived
}

public struct AutomationDefinition: Identifiable, Equatable, Sendable {
  public let id: String
  public let name: String
  public let schedule: AutomationSchedule
  public var nextRunAt: Date
  public var state: AutomationState
  public var version: Int
  public var missedPolicy: AutomationMissedPolicy
  public var limitPolicy: AutomationLimitPolicy

  public var isActive: Bool { state == .active }

  public init(
    id: String, name: String, schedule: AutomationSchedule, nextRunAt: Date, state: AutomationState,
    version: Int,
    missedPolicy: AutomationMissedPolicy, limitPolicy: AutomationLimitPolicy
  ) {
    self.id = id
    self.name = name
    self.schedule = schedule
    self.nextRunAt = nextRunAt
    self.state = state
    self.version = version
    self.missedPolicy = missedPolicy
    self.limitPolicy = limitPolicy
  }
}

/// A due snapshot read earlier by the timer. The runtime revalidates it before acting.
public struct AutomationDue: Equatable, Sendable {
  public let automationID: String
  public let version: Int
  public let nextRunAt: Date

  public init(automationID: String, version: Int, nextRunAt: Date) {
    self.automationID = automationID
    self.version = version
    self.nextRunAt = nextRunAt
  }
}

public enum AutomationSkipReason: String, Equatable, Sendable {
  case runOpen
  case usageLimit
  case modelUnavailable
  case dataUnchanged
}

public struct AutomationRun: Identifiable, Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case scheduled
    case manual
  }

  public enum Status: Equatable, Sendable {
    case pending
    case running
    case succeeded
    case failed
    case deferred
    case skipped
    case missed
    case cancelled
  }

  public let id: String
  public let automationID: String
  public let definitionVersion: Int
  public let kind: Kind
  public let scheduledFor: Date
  public let createdAt: Date
  public var status: Status
  public var startedAt: Date?
  public var finishedAt: Date?
  public var error: String?
  public var missedCount: Int
  public var missedUntil: Date?
  public var missedCountTruncated: Bool
  public var reason: AutomationSkipReason?
  public var postsMessage: Bool
  public var resultID: String?
}

public struct AutomationLimits: Equatable, Sendable {
  public var maxAutomations: Int
  public var maxRunsPerDay: Int

  public init(maxAutomations: Int, maxRunsPerDay: Int) {
    self.maxAutomations = maxAutomations
    self.maxRunsPerDay = maxRunsPerDay
  }

  /// Provisional values from ADR 0010; they require evaluation.
  public static let standard = AutomationLimits(maxAutomations: 20, maxRunsPerDay: 96)
}

public enum AutomationPreCheck: Equatable, Sendable {
  case proceed
  case skip(AutomationSkipReason)
}

public enum AutomationRunOutcome: Equatable, Sendable {
  case reported(resultID: String)
  case nothingToReport
  case failed(String)
  case deferred(AutomationSkipReason)
}

/// In-memory Automation state. It owns the same rules a later persistent store must enforce.
public struct AutomationRuntime {
  private var definitionsByID: [String: AutomationDefinition] = [:]
  private var runKeys: Set<String> = []
  public private(set) var runs: [AutomationRun] = []
  private let calendar: Calendar
  private let limits: AutomationLimits

  public init(calendar: Calendar = .current, limits: AutomationLimits = .standard) {
    self.calendar = calendar
    self.limits = limits
  }

  public var definitions: [AutomationDefinition] {
    definitionsByID.values.sorted { $0.id < $1.id }
  }

  public func definition(_ id: String) -> AutomationDefinition? {
    definitionsByID[id]
  }

  @discardableResult
  public mutating func add(_ definition: AutomationDefinition) -> Bool {
    guard definitionsByID[definition.id] == nil, definitionsByID.count < limits.maxAutomations
    else {
      return false
    }
    definitionsByID[definition.id] = definition
    return true
  }

  public mutating func update(_ definition: AutomationDefinition) {
    guard definitionsByID[definition.id] != nil else { return }
    definitionsByID[definition.id] = definition
  }

  /// Runs are retained with their Automation, so they are deleted with it.
  @discardableResult
  public mutating func removeAutomation(_ id: String) -> Bool {
    guard definitionsByID.removeValue(forKey: id) != nil else { return false }
    runs.removeAll { $0.automationID == id }
    return true
  }

  public func runs(for automationID: String) -> [AutomationRun] {
    runs.filter { $0.automationID == automationID }
  }

  public func liveRun(for automationID: String) -> AutomationRun? {
    runs.first {
      $0.automationID == automationID
        && ($0.status == .pending || $0.status == .running || $0.status == .deferred)
    }
  }

  /// The earliest active schedule, used to arm the foreground timer or a BGTask request.
  public func nextDueAt() -> Date? {
    definitionsByID.values.filter { $0.state == .active }.map(\.nextRunAt).min()
  }

  /// A manual request joins the live run instead of starting a second one.
  @discardableResult
  public mutating func startManual(_ automationID: String, now: Date) -> AutomationRun? {
    guard let definition = definitionsByID[automationID], definition.state == .active else {
      return nil
    }
    if let live = liveRun(for: automationID) { return live }
    let run = makeRun(for: definition, kind: .manual, scheduledFor: now, now: now)
    runs.append(run)
    return run
  }

  /// Processes whatever is due at `now` without an earlier due snapshot.
  @discardableResult
  public mutating func processDue(now: Date) -> [AutomationRun] {
    let due = definitionsByID.values
      .filter { $0.state == .active && $0.nextRunAt <= now }
      .map { AutomationDue(automationID: $0.id, version: $0.version, nextRunAt: $0.nextRunAt) }
    return processDue(due, now: now)
  }

  @discardableResult
  public mutating func processDue(
    _ due: [AutomationDue], now: Date, usageLimited: Bool = false,
    preCheck: (AutomationDefinition) -> AutomationPreCheck = { _ in .proceed }
  ) -> [AutomationRun] {
    var created: [AutomationRun] = []
    for item in due {
      guard var definition = definitionsByID[item.automationID],
        definition.state == .active,
        definition.version == item.version,
        definition.nextRunAt == item.nextRunAt,
        runsCreated(today: now) < limits.maxRunsPerDay
      else { continue }

      if case .once = definition.schedule.kind {
        created += processOnce(&definition, first: item.nextRunAt, preCheck: preCheck, now: now)
      } else {
        created += processRecurring(
          &definition, first: item.nextRunAt, now: now, usageLimited: usageLimited,
          preCheck: preCheck)
      }
    }
    return created
  }

  private mutating func processOnce(
    _ definition: inout AutomationDefinition, first: Date,
    preCheck: (AutomationDefinition) -> AutomationPreCheck, now: Date
  ) -> [AutomationRun] {
    defer {
      definition.state = .archived
      store(definition)
    }
    if liveRun(for: definition.id) != nil {
      guard
        let run = appendMissedRun(
          for: definition, .init(first: first, until: first, count: 1, truncated: false),
          reason: .runOpen, now: now)
      else { return [] }
      return [run]
    }
    guard
      let run = createScheduledRun(
        for: definition, scheduledFor: first, preCheck: preCheck, now: now)
    else { return [] }
    return [run]
  }

  private mutating func processRecurring(
    _ definition: inout AutomationDefinition, first: Date, now: Date, usageLimited: Bool,
    preCheck: (AutomationDefinition) -> AutomationPreCheck
  ) -> [AutomationRun] {
    let missed = definition.schedule.missedOccurrences(from: first, until: now)
    defer {
      definition.nextRunAt = missed.next
      store(definition)
    }
    let live = liveRun(for: definition.id) != nil
    if live || usageLimited {
      if live || definition.limitPolicy == .skip {
        let reason: AutomationSkipReason = live ? .runOpen : .usageLimit
        guard
          let run = appendMissedRun(
            for: definition,
            .init(
              first: first, until: missed.last, count: missed.count, truncated: missed.truncated),
            reason: reason, now: now)
        else { return [] }
        return [run]
      }
      return deferLatestRun(for: definition, first: first, missed: missed, now: now)
    }
    switch definition.missedPolicy {
    case .runOnce:
      var created: [AutomationRun] = []
      if missed.count > 1, let previous = missed.previous,
        let run = appendMissedRun(
          for: definition,
          .init(
            first: first, until: previous, count: missed.count - 1, truncated: missed.truncated),
          reason: nil, now: now)
      {
        created.append(run)
      }
      if let run = createScheduledRun(
        for: definition, scheduledFor: missed.last, preCheck: preCheck, now: now)
      {
        created.append(run)
      }
      return created
    case .skip:
      guard
        let run = appendMissedRun(
          for: definition,
          .init(
            first: first, until: missed.last, count: missed.count, truncated: missed.truncated),
          reason: nil, now: now)
      else { return [] }
      return [run]
    }
  }

  /// The usage limit is reached and the policy is to wait: earlier occurrences stay missed and
  /// the latest run is deferred until an execution opportunity resumes it.
  private mutating func deferLatestRun(
    for definition: AutomationDefinition, first: Date, missed: MissedOccurrences, now: Date
  ) -> [AutomationRun] {
    var created: [AutomationRun] = []
    if missed.count > 1, let previous = missed.previous,
      let run = appendMissedRun(
        for: definition,
        .init(first: first, until: previous, count: missed.count - 1, truncated: missed.truncated),
        reason: nil, now: now)
    {
      created.append(run)
    }
    guard let run = appendScheduledRun(for: definition, scheduledFor: missed.last, now: now),
      let index = runs.firstIndex(where: { $0.id == run.id })
    else { return created }
    runs[index].status = .deferred
    runs[index].reason = .usageLimit
    created.append(runs[index])
    return created
  }

  public mutating func finish(_ runID: String, outcome: AutomationRunOutcome, now: Date) {
    guard let index = runs.firstIndex(where: { $0.id == runID }) else { return }
    switch outcome {
    case .reported(let resultID):
      runs[index].status = .succeeded
      runs[index].resultID = resultID
      runs[index].postsMessage = true
      runs[index].finishedAt = now
    case .nothingToReport:
      runs[index].status = .succeeded
      runs[index].postsMessage = false
      runs[index].finishedAt = now
    case .failed(let message):
      runs[index].status = .failed
      runs[index].error = message
      runs[index].finishedAt = now
    case .deferred(let reason):
      runs[index].status = .deferred
      runs[index].reason = reason
    }
  }

  /// Deferred runs wait for an execution opportunity; they never retry in a loop.
  @discardableResult
  public mutating func resumeDeferred(now: Date) -> [AutomationRun] {
    var resumed: [AutomationRun] = []
    var resumedAutomations: Set<String> = []
    for index in runs.indices where runs[index].status == .deferred {
      guard resumedAutomations.insert(runs[index].automationID).inserted else { continue }
      runs[index].status = .pending
      runs[index].reason = nil
      resumed.append(runs[index])
    }
    return resumed
  }

  private mutating func store(_ definition: AutomationDefinition) {
    definitionsByID[definition.id] = definition
  }

  private func runsCreated(today now: Date) -> Int {
    runs.filter {
      $0.status != .missed && calendar.isDate($0.createdAt, inSameDayAs: now)
    }.count
  }

  private mutating func createScheduledRun(
    for definition: AutomationDefinition, scheduledFor: Date,
    preCheck: (AutomationDefinition) -> AutomationPreCheck, now: Date
  ) -> AutomationRun? {
    guard let run = appendScheduledRun(for: definition, scheduledFor: scheduledFor, now: now) else {
      return nil
    }
    guard case .skip(let reason) = preCheck(definition),
      let index = runs.firstIndex(where: { $0.id == run.id })
    else { return run }
    runs[index].status = .skipped
    runs[index].reason = reason
    runs[index].finishedAt = now
    runs[index].postsMessage = false
    return runs[index]
  }

  private mutating func appendScheduledRun(
    for definition: AutomationDefinition, scheduledFor: Date, now: Date
  ) -> AutomationRun? {
    let key =
      "\(definition.id):\(definition.version):\(scheduledFor.timeIntervalSinceReferenceDate)"
    guard !runKeys.contains(key) else { return nil }
    runKeys.insert(key)
    let run = makeRun(for: definition, kind: .scheduled, scheduledFor: scheduledFor, now: now)
    runs.append(run)
    return run
  }

  /// One place builds a run, so every run starts from the same shape.
  private func makeRun(
    for definition: AutomationDefinition, kind: AutomationRun.Kind, scheduledFor: Date, now: Date
  ) -> AutomationRun {
    AutomationRun(
      id: UUID().uuidString, automationID: definition.id, definitionVersion: definition.version,
      kind: kind, scheduledFor: scheduledFor, createdAt: now, status: .pending, startedAt: nil,
      finishedAt: nil, error: nil, missedCount: 0, missedUntil: nil, missedCountTruncated: false,
      reason: nil, postsMessage: true, resultID: nil)
  }

  private struct MissedRange {
    let first: Date
    let until: Date
    let count: Int
    let truncated: Bool
  }

  /// One record per missed range. Consecutive skips with the same reason extend the latest record.
  private mutating func appendMissedRun(
    for definition: AutomationDefinition, _ range: MissedRange, reason: AutomationSkipReason?,
    now: Date
  ) -> AutomationRun? {
    if let index = runs.lastIndex(where: { $0.automationID == definition.id }),
      runs[index].status == .missed,
      runs[index].reason == reason,
      let previousEnd = runs[index].missedUntil ?? Optional(runs[index].scheduledFor),
      (try? definition.schedule.nextOccurrence(after: previousEnd)) == range.first
    {
      runs[index].missedCount += range.count
      runs[index].missedUntil = range.until
      runs[index].missedCountTruncated = runs[index].missedCountTruncated || range.truncated
      return runs[index]
    }
    let key =
      "missed:\(definition.id):\(definition.version):\(range.first.timeIntervalSinceReferenceDate)"
    guard !runKeys.contains(key) else { return nil }
    runKeys.insert(key)
    let run = AutomationRun(
      id: UUID().uuidString, automationID: definition.id, definitionVersion: definition.version,
      kind: .scheduled, scheduledFor: range.first, createdAt: now,
      status: reason == nil ? .missed : .skipped, startedAt: nil,
      finishedAt: now, error: nil, missedCount: range.count,
      missedUntil: range.count > 1 ? range.until : nil,
      missedCountTruncated: range.truncated,
      reason: reason, postsMessage: false, resultID: nil)
    runs.append(run)
    return run
  }
}
