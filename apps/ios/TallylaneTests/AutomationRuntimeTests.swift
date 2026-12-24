import XCTest

@testable import TallylanePrototype

final class AutomationRuntimeTests: XCTestCase {
  var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 7 * 60 * 60) ?? .gmt
    return calendar
  }

  func instant(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0)
    -> Date
  {
    guard
      let date = calendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    else {
      preconditionFailure("calendar could not build \(year)-\(month)-\(day) \(hour):\(minute)")
    }
    return date
  }

  func dailyDefinition(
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
}
