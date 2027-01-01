import Foundation

/// Automation Missed Policy.
public enum AutomationMissedPolicy: Equatable, Sendable {
  case runOnce
  case skip
}

/// Automation Limit Policy.
public enum AutomationLimitPolicy: Equatable, Sendable {
  case wait
  case skip
}

/// Automation State.
public enum AutomationState: String, Equatable, Sendable {
  case draft, awaitingApproval, active, paused, archived
}

/// Automation Definition.
public struct AutomationDefinition: Identifiable, Equatable, Sendable {
  /// Stable identifier.
  public let id: String
  /// Name.
  public let name: String
  /// Schedule.
  public let schedule: AutomationSchedule
  /// Next Run At.
  public var nextRunAt: Date
  /// State.
  public var state: AutomationState
  /// Version.
  public var version: Int
  /// Missed Policy.
  public var missedPolicy: AutomationMissedPolicy
  /// Limit Policy.
  public var limitPolicy: AutomationLimitPolicy

  /// Is Active.
  public var isActive: Bool { state == .active }

  /// Creates a value.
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

/// A due snapshot read earlier by the timer.
///
/// The runtime revalidates it before acting.
public struct AutomationDue: Equatable, Sendable {
  /// Identifier of the Automation that is due.
  public let automationID: String
  /// Version.
  public let version: Int
  /// Next Run At.
  public let nextRunAt: Date

  /// Creates a value.
  public init(automationID: String, version: Int, nextRunAt: Date) {
    self.automationID = automationID
    self.version = version
    self.nextRunAt = nextRunAt
  }
}

/// Automation Skip Reason.
public enum AutomationSkipReason: String, Equatable, Sendable {
  case runOpen
  case usageLimit
  case modelUnavailable
  case dataUnchanged
}

/// Automation Run.
public struct AutomationRun: Identifiable, Equatable, Sendable {
  /// Kind.
  public enum Kind: Equatable, Sendable {
    case scheduled
    case manual
  }

  /// Status.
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

  /// Stable identifier.
  public let id: String
  /// Automation ID.
  public let automationID: String
  /// Definition Version.
  public let definitionVersion: Int
  /// Kind.
  public let kind: Kind
  /// Scheduled For.
  public let scheduledFor: Date
  /// Created At.
  public let createdAt: Date
  /// Status.
  public var status: Status
  /// Started At.
  public var startedAt: Date?
  /// Finished At.
  public var finishedAt: Date?
  /// Error.
  public var error: String?
  /// Missed Count.
  public var missedCount: Int
  /// Missed Until.
  public var missedUntil: Date?
  /// Missed Count Truncated.
  public var missedCountTruncated: Bool
  /// Reason.
  public var reason: AutomationSkipReason?
  /// Posts Message.
  public var postsMessage: Bool
  /// Result ID.
  public var resultID: String?
}

/// Automation Limits.
public struct AutomationLimits: Equatable, Sendable {
  /// Max Automations.
  public var maxAutomations: Int
  /// Max Runs Per Day.
  public var maxRunsPerDay: Int

  /// Creates a value.
  public init(maxAutomations: Int, maxRunsPerDay: Int) {
    self.maxAutomations = maxAutomations
    self.maxRunsPerDay = maxRunsPerDay
  }

  /// Provisional values from ADR 0010; they require evaluation.
  public static let standard = AutomationLimits(maxAutomations: 20, maxRunsPerDay: 96)
}

/// Automation Pre Check.
public enum AutomationPreCheck: Equatable, Sendable {
  case proceed
  case skip(AutomationSkipReason)
}

/// Automation Run Outcome.
public enum AutomationRunOutcome: Equatable, Sendable {
  case reported(resultID: String)
  case nothingToReport
  case failed(String)
  case deferred(AutomationSkipReason)
}

/// In-memory Automation state.
///
/// It owns the same rules a later persistent store must enforce.
public struct AutomationRuntime {
  var definitionsByID: [String: AutomationDefinition] = [:]
  var runKeys: Set<String> = []
  /// Runs.
  public internal(set) var runs: [AutomationRun] = []
  let calendar: Calendar
  let limits: AutomationLimits

  /// Creates a value.
  public init(calendar: Calendar = .current, limits: AutomationLimits = .standard) {
    self.calendar = calendar
    self.limits = limits
  }

  /// Definitions.
  public var definitions: [AutomationDefinition] {
    definitionsByID.values.sorted { $0.id < $1.id }
  }

  /// Definition.
  public func definition(_ id: String) -> AutomationDefinition? {
    definitionsByID[id]
  }

  /// Add.
  @discardableResult
  public mutating func add(_ definition: AutomationDefinition) -> Bool {
    guard definitionsByID[definition.id] == nil, definitionsByID.count < limits.maxAutomations
    else {
      return false
    }
    definitionsByID[definition.id] = definition
    return true
  }

  /// Update.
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

  /// Runs.
  public func runs(for automationID: String) -> [AutomationRun] {
    runs.filter { $0.automationID == automationID }
  }

  /// Live Run.
  public func liveRun(for automationID: String) -> AutomationRun? {
    runs.first {
      $0.automationID == automationID
        && ($0.status == .pending || $0.status == .running || $0.status == .deferred)
    }
  }

  /// The earliest active schedule, used to arm the foreground timer or a BGTask request.
  ///
  /// Once the daily run limit is reached nothing can start until tomorrow, so an occurrence that
  /// is already due waits until then instead of waking the timer again and again.
  public func nextDueAt(now: Date) -> Date? {
    guard let next = definitionsByID.values.filter({ $0.state == .active }).map(\.nextRunAt).min()
    else { return nil }
    guard runsCreated(today: now) >= limits.maxRunsPerDay,
      let tomorrow = calendar.dateInterval(of: .day, for: now)?.end
    else { return next }
    return max(next, tomorrow)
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

  /// Process Due.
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

}
