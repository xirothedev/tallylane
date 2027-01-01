import Foundation

extension AutomationRuntime {
  mutating func processOnce(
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

  mutating func processRecurring(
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

  /// The usage limit is reached and the policy is to wait: earlier occurrences stay missed and the
  /// latest run is deferred until an execution opportunity resumes it.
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

  /// Finish.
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

  /// Occurrences that never ran do not use up the daily limit.
  func runsCreated(today now: Date) -> Int {
    runs.filter {
      ![.missed, .skipped].contains($0.status)
        && calendar.isDate($0.createdAt, inSameDayAs: now)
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
  func makeRun(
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

  /// One record per missed range.
  ///
  /// Consecutive skips with the same reason extend the latest record.
  private mutating func appendMissedRun(
    for definition: AutomationDefinition, _ range: MissedRange, reason: AutomationSkipReason?,
    now: Date
  ) -> AutomationRun? {
    if let index = runs.lastIndex(where: { $0.automationID == definition.id }),
      [.missed, .skipped].contains(runs[index].status),
      runs[index].reason == reason,
      let previousEnd = runs[index].missedUntil ?? Optional(runs[index].scheduledFor),
      (try? definition.schedule.nextOccurrence(after: previousEnd)) == range.first
    {
      // A single skipped run carries no count of its own.
      runs[index].missedCount = max(runs[index].missedCount, 1) + range.count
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
