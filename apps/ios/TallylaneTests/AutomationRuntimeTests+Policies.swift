import XCTest

@testable import TallylanePrototype

extension AutomationRuntimeTests {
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

  func testConsecutiveSkipsWhileARunIsLiveShareOneRecordAndNoLimit() throws {
    var runtime = AutomationRuntime(
      calendar: calendar, limits: AutomationLimits(maxAutomations: 5, maxRunsPerDay: 1))
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    XCTAssertEqual(runtime.processDue(now: instant(2026, 12, 12, 9, 1)).count, 1)

    _ = runtime.processDue(now: instant(2026, 12, 13, 9, 1))
    let extended = runtime.processDue(now: instant(2026, 12, 14, 9, 1))

    XCTAssertEqual(runtime.runs(for: "rent").count, 2)
    XCTAssertEqual(extended.first?.missedCount, 2)
    XCTAssertEqual(extended.first?.missedUntil, instant(2026, 12, 14, 9))
    XCTAssertEqual(runtime.runsCreated(today: instant(2026, 12, 13, 10)), 0)
  }

  func testDailyLimitPutsTheNextWakeOffUntilTomorrow() throws {
    var runtime = AutomationRuntime(
      calendar: calendar, limits: AutomationLimits(maxAutomations: 5, maxRunsPerDay: 1))
    runtime.add(try dailyDefinition(id: "a", nextRunAt: instant(2026, 12, 12, 9)))
    runtime.add(try dailyDefinition(id: "b", nextRunAt: instant(2026, 12, 12, 9)))
    let now = instant(2026, 12, 12, 9, 1)
    XCTAssertEqual(runtime.processDue(now: now).count, 1)

    XCTAssertEqual(runtime.nextDueAt(now: now), instant(2026, 12, 13, 0))
    XCTAssertEqual(runtime.processDue(now: instant(2026, 12, 13, 0)).count, 1)
  }

  func testDeferredRunBlocksASecondRunUntilItResumes() throws {
    var runtime = AutomationRuntime(calendar: calendar)
    runtime.add(try dailyDefinition(nextRunAt: instant(2026, 12, 12, 9)))
    let first =
      runtime.processDue(
        [AutomationDue(automationID: "rent", version: 1, nextRunAt: instant(2026, 12, 12, 9))],
        now: instant(2026, 12, 12, 9, 1)
      ).first ?? { preconditionFailure("expected a run") }()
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
    let live =
      runtime.runs(for: "rent").first { $0.status == .pending }
      ?? { preconditionFailure("expected a pending run") }()
    runtime.finish(live.id, outcome: .nothingToReport, now: instant(2026, 12, 3, 12))
    var definition = runtime.definition("rent") ?? { preconditionFailure("missing rent") }()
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
    var definition = runtime.definition("rent") ?? { preconditionFailure("missing rent") }()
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
