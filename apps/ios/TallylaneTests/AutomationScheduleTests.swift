import XCTest

@testable import TallylanePrototype

final class AutomationScheduleTests: XCTestCase {
  private var hoChiMinh: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 7 * 60 * 60) ?? .gmt
    return calendar
  }

  private func instant(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    guard
      let date = hoChiMinh.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    else {
      preconditionFailure("calendar could not build \(year)-\(month)-\(day) \(hour):\(minute)")
    }
    return date
  }

  func testStoredKindIsValidatedAtConstruction() throws {
    let time = try TimeOfDay(hour: 9, minute: 0)
    XCTAssertThrowsError(
      try AutomationSchedule(kind: .weekly(weekday: 9, time), timeZone: "Asia/Ho_Chi_Minh")
    ) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidSchedule)
    }
    XCTAssertThrowsError(
      try AutomationSchedule(kind: .monthly(day: 40, time), timeZone: "Asia/Ho_Chi_Minh")
    ) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidSchedule)
    }
    XCTAssertThrowsError(
      try AutomationSchedule(
        kind: .interval(amount: 5, unit: .minutes, anchorAt: Date()), timeZone: "Asia/Ho_Chi_Minh")
    ) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .intervalTooShort)
    }
    XCTAssertNoThrow(
      try AutomationSchedule(kind: .daily(time), timeZone: "Asia/Ho_Chi_Minh"))
  }

  func testDailyScheduleKeepsItsOwnTimeZone() throws {
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 9, minute: 30), timeZone: "Asia/Ho_Chi_Minh")
    let after = instant(2026, 12, 12, 10, 0)

    let next = try schedule.nextOccurrence(after: after)

    let parts = hoChiMinh.dateComponents([.year, .month, .day, .hour, .minute], from: next)
    XCTAssertEqual(parts.year, 2026)
    XCTAssertEqual(parts.month, 12)
    XCTAssertEqual(parts.day, 13)
    XCTAssertEqual(parts.hour, 9)
    XCTAssertEqual(parts.minute, 30)
  }

  func testWeeklyScheduleSkipsToTheChosenWeekday() throws {
    // 2026-12-12 is a Saturday; the next Monday is 2026-12-14.
    let schedule = try AutomationSchedule(
      weeklyOn: 2, at: TimeOfDay(hour: 8, minute: 0), timeZone: "Asia/Ho_Chi_Minh")
    let after = instant(2026, 12, 12, 10, 0)

    let next = try schedule.nextOccurrence(after: after)

    let parts = hoChiMinh.dateComponents([.year, .month, .day, .hour, .minute], from: next)
    XCTAssertEqual(parts.day, 14)
    XCTAssertEqual(parts.hour, 8)
    XCTAssertEqual(parts.minute, 0)
  }

  func testMonthlyScheduleSkipsMonthsWithoutThatDay() throws {
    let schedule = try AutomationSchedule(
      monthlyOn: 31, at: TimeOfDay(hour: 9, minute: 0), timeZone: "Asia/Ho_Chi_Minh")
    let after = instant(2027, 1, 31, 12, 0)

    let next = try schedule.nextOccurrence(after: after)

    let parts = hoChiMinh.dateComponents([.year, .month, .day, .hour, .minute], from: next)
    XCTAssertEqual(parts.year, 2027)
    XCTAssertEqual(parts.month, 3)
    XCTAssertEqual(parts.day, 31)
    XCTAssertEqual(parts.hour, 9)
  }

  func testOnceScheduleResolvesItsLocalDateThenExpires() throws {
    let schedule = try AutomationSchedule(
      onceOn: ScheduleDate(year: 2026, month: 12, day: 20), at: TimeOfDay(hour: 18, minute: 0),
      timeZone: "Asia/Ho_Chi_Minh")
    let after = instant(2026, 12, 12, 0, 0)

    let next = try schedule.nextOccurrence(after: after)

    let parts = hoChiMinh.dateComponents([.year, .month, .day, .hour, .minute], from: next)
    XCTAssertEqual(parts.day, 20)
    XCTAssertEqual(parts.hour, 18)
    XCTAssertThrowsError(try schedule.nextOccurrence(after: next)) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .onceHasPassed)
    }
  }

  func testIntervalScheduleCountsFromItsAnchor() throws {
    let anchor = instant(2026, 12, 12, 8, 0)
    let schedule = try AutomationSchedule(
      every: 3, .hours, anchorAt: anchor, timeZone: "Asia/Ho_Chi_Minh")

    let next = try schedule.nextOccurrence(after: instant(2026, 12, 12, 9, 30))

    XCTAssertEqual(next, anchor.addingTimeInterval(3 * 3_600))
  }

  func testDaylightSavingGapMovesToTheNextValidLocalTime() throws {
    var newYork = Calendar(identifier: .gregorian)
    newYork.timeZone =
      TimeZone(identifier: "America/New_York") ?? { preconditionFailure("missing New York") }()
    // 2026-03-08: clocks jump from 02:00 to 03:00, so 02:30 does not exist.
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 2, minute: 30), timeZone: "America/New_York")
    let midnight =
      newYork.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 0, minute: 0))
      ?? { preconditionFailure("missing DST midnight") }()

    let next = try schedule.nextOccurrence(after: midnight)

    let parts = newYork.dateComponents([.day, .hour, .minute], from: next)
    XCTAssertEqual(parts.day, 8)
    XCTAssertEqual(parts.hour, 3)
    XCTAssertEqual(parts.minute, 0)
  }

  func testDaylightSavingFoldRunsOnceAtTheFirstOccurrence() throws {
    let newYork =
      TimeZone(identifier: "America/New_York") ?? { preconditionFailure("missing New York") }()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = newYork
    // 2026-11-01: 01:30 happens twice, first at UTC-4 and then at UTC-5.
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 1, minute: 30), timeZone: "America/New_York")
    let midnight =
      calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0, minute: 0))
      ?? { preconditionFailure("missing fold midnight") }()

    let first = try schedule.nextOccurrence(after: midnight)
    let second = try schedule.nextOccurrence(after: first)

    XCTAssertEqual(newYork.secondsFromGMT(for: first), -4 * 3_600)
    let parts = calendar.dateComponents([.day, .hour, .minute], from: second)
    XCTAssertEqual(parts.day, 2)
    XCTAssertEqual(parts.hour, 1)
    XCTAssertEqual(newYork.secondsFromGMT(for: second), -5 * 3_600)
  }

  func testUtcScheduleUsesTheSameControl() throws {
    let schedule = try AutomationSchedule(dailyAt: TimeOfDay(hour: 9, minute: 0), timeZone: "UTC")
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = .gmt
    let after =
      utc.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 10, minute: 0))
      ?? { preconditionFailure("missing UTC instant") }()

    let next = try schedule.nextOccurrence(after: after)

    let parts = utc.dateComponents([.day, .hour, .minute], from: next)
    XCTAssertEqual(parts.day, 13)
    XCTAssertEqual(parts.hour, 9)
    XCTAssertEqual(parts.minute, 0)
  }

  func testExactlyDueInstantAdvancesToTheNextOccurrence() throws {
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 9, minute: 0), timeZone: "Asia/Ho_Chi_Minh")
    let due = instant(2026, 12, 12, 9, 0)

    XCTAssertEqual(try schedule.nextOccurrence(after: due), instant(2026, 12, 13, 9, 0))
  }

  func testOnceDateOutsideTheCalendarIsRejected() {
    XCTAssertThrowsError(
      try AutomationSchedule(
        onceOn: ScheduleDate(year: 2026, month: 13, day: 1), at: TimeOfDay(hour: 9, minute: 0),
        timeZone: "Asia/Ho_Chi_Minh")
    ) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidSchedule)
    }
  }

  func testMissedOccurrencesCountsEverySkippedOccurrence() throws {
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 9, minute: 0), timeZone: "Asia/Ho_Chi_Minh")
    let first = instant(2026, 12, 1, 9, 0)
    let now = instant(2026, 12, 5, 12, 0)

    let missed = schedule.missedOccurrences(from: first, until: now)

    XCTAssertEqual(missed.count, 5)
    XCTAssertFalse(missed.truncated)
    XCTAssertEqual(missed.last, instant(2026, 12, 5, 9, 0))
    XCTAssertEqual(missed.previous, instant(2026, 12, 4, 9, 0))
    XCTAssertEqual(missed.next, instant(2026, 12, 6, 9, 0))
  }

  func testCollapseKeepsOnlyTheLatestMissedOccurrence() throws {
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 9, minute: 0), timeZone: "Asia/Ho_Chi_Minh")
    let first = instant(2026, 12, 1, 9, 0)
    let now = instant(2026, 12, 5, 12, 0)

    let collapsed = try schedule.collapseMissedOccurrences(from: first, until: now)

    XCTAssertEqual(collapsed.scheduledFor, instant(2026, 12, 5, 9, 0))
    XCTAssertEqual(collapsed.nextRunAt, instant(2026, 12, 6, 9, 0))
  }

  func testInvalidTimeZoneIsRejected() {
    XCTAssertThrowsError(
      try AutomationSchedule(dailyAt: TimeOfDay(hour: 9, minute: 0), timeZone: "Mars/Olympus")
    ) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidTimeZone)
    }
  }

  func testIntervalShorterThanTheMinimumIsRejected() {
    XCTAssertThrowsError(
      try AutomationSchedule(
        every: 10, .minutes, anchorAt: Date(), timeZone: "Asia/Ho_Chi_Minh")
    ) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .intervalTooShort)
    }
  }
}
