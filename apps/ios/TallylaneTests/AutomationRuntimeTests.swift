import XCTest

@testable import TallylanePrototype

final class AutomationRuntimeTests: XCTestCase {
  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
    return calendar
  }

  private func instant(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0)
    -> Date
  {
    calendar.date(
      from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  private func dailyDefinition(
    id: String = "rent", nextRunAt: Date, missedPolicy: AutomationMissedPolicy = .runOnce,
    limitPolicy: AutomationLimitPolicy = .wait
  ) throws -> AutomationDefinition {
    AutomationDefinition(
      id: id, name: id,
      schedule: try AutomationSchedule(
        dailyAt: TimeOfDay(hour: 9, minute: 0), timeZone: "Asia/Ho_Chi_Minh"),
      nextRunAt: nextRunAt, state: .active, version: 1, missedPolicy: missedPolicy,
      limitPolicy: limitPolicy)
  }

  func testDueAutomationCreatesOneRunAndAdvancesTheTrigger() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    let definition = try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9))
    runtime.add(definition)
    let due = AutomationDue(
      automationID: definition.id, version: 1, nextRunAt: definition.nextRunAt)

    let created = runtime.processDue([due], now: instant(2026, 12, 12, 9, 1))

    XCTAssertEqual(created.count, 1)
    XCTAssertEqual(created.first?.status, .pending)
    XCTAssertEqual(created.first?.scheduledFor, instant(2026, 12, 12, 9))
    XCTAssertEqual(runtime.definition("rent")?.nextRunAt, instant(2026, 12, 13, 9))
  }

  func testStaleDueSnapshotDoesNotRun() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    let definition = try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9))
    runtime.add(definition)
    let stale = AutomationDue(
      automationID: definition.id, version: 1, nextRunAt: definition.nextRunAt)
    var edited = definition
    edited.version = 2
    edited.nextRunAt = instant(2026, 12, 12, 10)
    runtime.update(edited)

    XCTAssertTrue(runtime.processDue([stale], now: instant(2026, 12, 12, 10, 1)).isEmpty)
    XCTAssertEqual(runtime.definition("rent")?.nextRunAt, instant(2026, 12, 12, 10))
  }

  func testSecondDueOccurrenceIsRecordedWhileARunIsLive() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    let definition = try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9))
    runtime.add(definition)
    let first = AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))
    XCTAssertEqual(runtime.processDue([first], now: instant(2026, 12, 12, 9, 1)).count, 1)

    let second = AutomationDue(
      automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 13, 9))
    let created = runtime.processDue([second], now: instant(2026, 12, 13, 9, 1))

    XCTAssertEqual(created.count, 1)
    XCTAssertEqual(created.first?.status, .skipped)
    XCTAssertEqual(created.first?.reason, .runOpen)
    XCTAssertEqual(runtime.definition("rent")?.nextRunAt, instant(2026, 12, 14, 9))
  }

  func testManualRequestJoinsTheLiveRun() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    let definition = try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9))
    runtime.add(definition)
    let scheduled = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1)
    ).first

    let manual = runtime.startManual("rent", now: instant(2026, 12, 12, 10))

    XCTAssertEqual(manual?.id, scheduled?.id)
    XCTAssertEqual(runtime.runs(for: "rent").count, 1)
  }

  func testRunOncePolicyKeepsOnlyTheLatestMissedOccurrence() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 1, 9)))
    let due = AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 1, 9))

    let created = runtime.processDue([due], now: instant(2026, 12, 5, 12))

    XCTAssertEqual(created.count, 2)
    let missed = created.first { $0.status == .missed }
    XCTAssertEqual(missed?.missedCount, 4)
    XCTAssertEqual(missed?.missedUntil, instant(2026, 12, 4, 9))
    XCTAssertEqual(created.first { $0.status == .pending }?.scheduledFor, instant(2026, 12, 5, 9))
    XCTAssertEqual(runtime.definition("rent")?.nextRunAt, instant(2026, 12, 6, 9))
  }

  func testSkipPolicyRecordsEveryMissedOccurrence() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 1, 9), missedPolicy: .skip))
    let due = AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 1, 9))

    let created = runtime.processDue([due], now: instant(2026, 12, 5, 12))

    XCTAssertEqual(created.count, 1)
    XCTAssertEqual(created.first?.status, .missed)
    XCTAssertEqual(created.first?.missedCount, 5)
    XCTAssertEqual(created.first?.missedUntil, instant(2026, 12, 5, 9))
    XCTAssertEqual(runtime.definition("rent")?.nextRunAt, instant(2026, 12, 6, 9))
  }

  func testQuietRunStaysInHistoryWithoutPosting() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    let run = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1)
    ).first!

    runtime.finish(run.id, outcome: .nothingToReport, now: instant(2026, 12, 12, 9, 2))

    let settled = runtime.runs(for: "rent").first
    XCTAssertEqual(settled?.status, .succeeded)
    XCTAssertEqual(settled?.postsMessage, false)
  }

  func testReportedRunPostsWithItsResult() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    let run = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1)
    ).first!

    runtime.finish(
      run.id, outcome: .reported(resultID: "result-1"), now: instant(2026, 12, 12, 9, 2))

    let settled = runtime.runs(for: "rent").first
    XCTAssertEqual(settled?.status, .succeeded)
    XCTAssertEqual(settled?.postsMessage, true)
    XCTAssertEqual(settled?.resultID, "result-1")
  }

  func testUnavailableModelDefersTheRunAndTheNextOpportunityResumesIt() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    let run = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1)
    ).first!
    runtime.finish(run.id, outcome: .deferred(.modelUnavailable), now: instant(2026, 12, 12, 9, 2))
    XCTAssertEqual(runtime.runs(for: "rent").first?.status, .deferred)

    let resumed = runtime.resumeDeferred(now: instant(2026, 12, 12, 10))

    XCTAssertEqual(resumed.map { $0.id }, [run.id])
    XCTAssertEqual(runtime.runs(for: "rent").first?.status, .pending)
    XCTAssertEqual(runtime.runs(for: "rent").count, 1)
  }

  func testPreCheckSkipIsRecordedWithoutALiveRun() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))

    let created = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1), preCheck: { _ in .skip(.dataUnchanged) })

    XCTAssertEqual(created.first?.status, .skipped)
    XCTAssertEqual(created.first?.reason, .dataUnchanged)
    XCTAssertNil(runtime.liveRun(for: "rent"))
  }

  func testAutomationLimitRejectsAdditionalDefinitions() throws {
    var runtime = AutomationRuntime(
      calendar: calendar, limits: AutomationLimits(maxAutomations: 1, maxRunsPerDay: 96))

    runtime.add(try dailyDefinition(id: "a", nextRunAt: instant(2026, 12, 12, 9)))
    runtime.add(try dailyDefinition(id: "b", nextRunAt: instant(2026, 12, 12, 9)))

    XCTAssertEqual(runtime.definitions.count, 1)
  }

  func testDailyRunLimitStopsNewRuns() throws {
    var runtime = AutomationRuntime(
      calendar: calendar, limits: AutomationLimits(maxAutomations: 5, maxRunsPerDay: 1))
    runtime.add(try dailyDefinition(id: "a", nextRunAt: instant(2026, 12, 12, 9)))
    runtime.add(try dailyDefinition(id: "b", nextRunAt: instant(2026, 12, 12, 9)))

    XCTAssertEqual(
      runtime.processDue(
        [AutomationDue(automationID: "a", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
        now: instant(2026, 12, 12, 9, 1)
      ).count, 1)
    XCTAssertTrue(
      runtime.processDue(
        [AutomationDue(automationID: "b", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
        now: instant(2026, 12, 12, 9, 2)
      ).isEmpty)
    XCTAssertEqual(runtime.definition("b")?.nextRunAt, instant(2026, 12, 12, 9))
  }

  func testTheSameOccurrenceCannotCreateTwoRuns() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    let due = AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))
    let first = runtime.processDue([due], now: instant(2026, 12, 12, 9, 1)).first!
    runtime.finish(
      first.id, outcome: .reported(resultID: "result-1"), now: instant(2026, 12, 12, 9, 2))

    var replayed = runtime.definition("rent")!
    replayed.nextRunAt = due.nextRunAt
    runtime.update(replayed)

    XCTAssertTrue(runtime.processDue([due], now: instant(2026, 12, 12, 9, 2)).isEmpty)
    XCTAssertEqual(runtime.runs(for: "rent").count, 1)
  }

  func testNextDueAtUsesOnlyActiveDefinitions() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    var draft = try dailyDefinition(id: "draft", nextRunAt: instant(2026, 12, 12, 8))
    draft.state = .draft
    runtime.add(draft)
    runtime.add(try dailyDefinition(id: "active", nextRunAt: instant(2026, 12, 12, 9)))

    XCTAssertEqual(runtime.nextDueAt(), instant(2026, 12, 12, 9))
  }

  func testProcessingByTimeRunsOnlyDueActiveWork() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))

    XCTAssertTrue(runtime.processDue(now: instant(2026, 12, 12, 8)).isEmpty)
    XCTAssertEqual(runtime.processDue(now: instant(2026, 12, 12, 9, 1)).count, 1)
  }

  func testTimerArmsOnlyWhileActiveAndResumesAfterSuspend() {
    var timer = AutomationTimer()
    let next = Date(timeIntervalSinceReferenceDate: 1_000)
    let now = Date(timeIntervalSinceReferenceDate: 900)

    XCTAssertEqual(timer.arm(nextDueAt: next, now: now), next)
    timer.suspend()
    XCTAssertNil(timer.scheduledWake)
    XCTAssertNil(timer.arm(nextDueAt: next, now: now))
    XCTAssertEqual(timer.resume(nextDueAt: next, now: now), next)
    XCTAssertFalse(timer.isDue(at: now))
    XCTAssertTrue(timer.isDue(at: next))
  }

  func testPreCheckProceedsWhenTheSourceTimeIsUnknown() {
    XCTAssertEqual(
      AutomationPreChecker.dataChanged(
        .init(
          lastSuccessfulRunAt: Date(timeIntervalSinceReferenceDate: 10),
          latestSourceChangeAt: nil)),
      .proceed)
    XCTAssertEqual(
      AutomationPreChecker.dataChanged(
        .init(lastSuccessfulRunAt: nil, latestSourceChangeAt: nil)), .proceed)
  }

  func testPreCheckSkipsOnlyWhenDataHasNotChangedSinceTheLastSuccess() {
    let success = Date(timeIntervalSinceReferenceDate: 100)

    XCTAssertEqual(
      AutomationPreChecker.dataChanged(
        .init(lastSuccessfulRunAt: nil, latestSourceChangeAt: success)),
      .proceed)
    XCTAssertEqual(
      AutomationPreChecker.dataChanged(
        .init(
          lastSuccessfulRunAt: success,
          latestSourceChangeAt: Date(timeIntervalSinceReferenceDate: 90))),
      .skip(.dataUnchanged))
    XCTAssertEqual(
      AutomationPreChecker.dataChanged(
        .init(
          lastSuccessfulRunAt: success,
          latestSourceChangeAt: Date(timeIntervalSinceReferenceDate: 110))),
      .proceed)
  }

  func testDreamRunsAtMostOncePerDayAndOnlyWhenIdle() {
    var cadence = DreamCadence()
    let now = instant(2026, 12, 12, 10)

    XCTAssertFalse(cadence.isDue(now: now, isIdle: false, calendar: calendar))
    XCTAssertTrue(cadence.isDue(now: now, isIdle: true, calendar: calendar))
    cadence.recordDream(at: now)
    XCTAssertFalse(
      cadence.isDue(now: now.addingTimeInterval(3_600), isIdle: true, calendar: calendar))
    XCTAssertTrue(
      cadence.isDue(now: now.addingTimeInterval(86_400), isIdle: true, calendar: calendar))
  }

  func testDraftAutomationDoesNotRun() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    var definition = try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9))
    definition.state = .draft
    runtime.add(definition)

    XCTAssertTrue(
      runtime.processDue(
        [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
        now: instant(2026, 12, 12, 9, 1)
      ).isEmpty)
    XCTAssertNil(runtime.startManual("rent", now: instant(2026, 12, 12, 10)))
  }

  func testOnceDueOccurrenceIsSkippedWhileAManualRunIsLive() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    let definition = AutomationDefinition(
      id: "once", name: "once",
      schedule: try AutomationSchedule(
        onceOn: ScheduleDate(year: 2026, month: 12, day: 12), at: TimeOfDay(hour: 9, minute: 0),
        timeZone: "Asia/Ho_Chi_Minh"),
      nextRunAt: instant(2026, 12, 12, 9), state: .active, version: 1, missedPolicy: .runOnce,
      limitPolicy: .wait)
    runtime.add(definition)
    let manual = runtime.startManual("once", now: instant(2026, 12, 12, 8))

    let created = runtime.processDue(
      [AutomationDue(automationID: "once", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1))

    XCTAssertEqual(created.first?.status, .skipped)
    XCTAssertEqual(created.first?.reason, .runOpen)
    XCTAssertEqual(runtime.definition("once")?.state, .archived)
    XCTAssertEqual(runtime.liveRun(for: "once")?.id, manual?.id)
  }

  func testDeferredRunBlocksASecondRunUntilItResumes() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    let first = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1)
    ).first!
    runtime.finish(
      first.id, outcome: .deferred(.modelUnavailable), now: instant(2026, 12, 12, 9, 2))

    let blocked = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 13, 9))],
      now: instant(2026, 12, 13, 9, 1))

    XCTAssertEqual(blocked.first?.status, .skipped)
    XCTAssertEqual(runtime.runs(for: "rent").filter { $0.status == .deferred }.count, 1)
    XCTAssertEqual(runtime.resumeDeferred(now: instant(2026, 12, 13, 10)).count, 1)
  }

  func testRemovingAnAutomationRemovesItsRuns() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
      now: instant(2026, 12, 12, 9, 1))

    XCTAssertTrue(runtime.removeAutomation("rent"))

    XCTAssertNil(runtime.definition("rent"))
    XCTAssertTrue(runtime.runs(for: "rent").isEmpty)
  }

  func testUpdatingAnUnknownAutomationDoesNotInsertIt() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.update(try dailyDefinition(id: "ghost", nextRunAt: instant(2026, 12, 12, 9)))
    XCTAssertNil(runtime.definition("ghost"))
  }

  func testOnceAutomationDeactivatesAfterItsRun() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    let definition = AutomationDefinition(
      id: "once", name: "once",
      schedule: try AutomationSchedule(
        onceOn: ScheduleDate(year: 2026, month: 12, day: 12), at: TimeOfDay(hour: 9, minute: 0),
        timeZone: "Asia/Ho_Chi_Minh"),
      nextRunAt: instant(2026, 12, 12, 9), state: .active, version: 1, missedPolicy: .runOnce,
      limitPolicy: .wait)
    runtime.add(definition)
    let due = AutomationDue(automationID: "once", version: 1, nextRunAt: definition.nextRunAt)

    XCTAssertEqual(runtime.processDue([due], now: instant(2026, 12, 12, 9, 5)).count, 1)
    XCTAssertEqual(runtime.definition("once")?.isActive, false)
  }

  func testUsageLimitWithWaitPolicyDefersTheLatestRun() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 1, 9)))
    let due = AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 1, 9))

    let created = runtime.processDue([due], now: instant(2026, 12, 5, 12), usageLimited: true)

    XCTAssertEqual(created.count, 2)
    XCTAssertEqual(created.first { $0.status == .missed }?.missedCount, 4)
    let deferred = created.first { $0.status == .deferred }
    XCTAssertEqual(deferred?.scheduledFor, instant(2026, 12, 5, 9))
    XCTAssertEqual(deferred?.reason, .usageLimit)
    XCTAssertEqual(runtime.definition("rent")?.nextRunAt, instant(2026, 12, 6, 9))
    XCTAssertEqual(runtime.resumeDeferred(now: instant(2026, 12, 5, 13)).first?.status, .pending)
  }

  func testUsageLimitWithSkipPolicyRecordsOnlyASkip() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(
      try dailyDefinition(nextRunAt: instant(2026, 12, 1, 9), limitPolicy: .skip))
    let due = AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 1, 9))

    let created = runtime.processDue([due], now: instant(2026, 12, 5, 12), usageLimited: true)

    XCTAssertEqual(created.count, 1)
    XCTAssertEqual(created.first?.status, .skipped)
    XCTAssertEqual(created.first?.reason, .usageLimit)
    XCTAssertTrue(runtime.runs(for: "rent").allSatisfy { $0.status != .deferred })
  }

  func testChangingTheMissedPolicyChangesTheNextCatchUp() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 1, 9), missedPolicy: .runOnce))
    _ = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 1, 9))],
      now: instant(2026, 12, 3, 12))
    let live = runtime.runs(for: "rent").first { $0.status == .pending }!
    runtime.finish(live.id, outcome: .nothingToReport, now: instant(2026, 12, 3, 12))
    var definition = runtime.definition("rent")!
    definition.missedPolicy = .skip
    runtime.update(definition)

    let created = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 4, 9))],
      now: instant(2026, 12, 4, 12))

    XCTAssertEqual(created.count, 1)
    XCTAssertEqual(created.first?.status, .missed)
    XCTAssertTrue(runtime.runs(for: "rent").allSatisfy { $0.status != .pending })
  }

  func testMissedRangeContinuesAcrossADefinitionVersionBump() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 1, 9), missedPolicy: .skip))
    _ = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 1, 9))],
      now: instant(2026, 12, 3, 12))
    var definition = runtime.definition("rent")!
    definition.version = 2
    runtime.update(definition)

    let created = runtime.processDue(
      [AutomationDue(automationID: "rent", version: 2, nextRunAt: instant(2026, 12, 4, 9))],
      now: instant(2026, 12, 4, 12))

    XCTAssertEqual(created.count, 1)
    XCTAssertEqual(created.first?.missedCount, 4)
    XCTAssertEqual(created.first?.missedUntil, instant(2026, 12, 4, 9))
  }
}
