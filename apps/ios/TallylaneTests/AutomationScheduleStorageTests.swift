import XCTest

@testable import TallylanePrototype

final class AutomationScheduleStorageTests: XCTestCase {
  private func allKinds() throws -> [AutomationSchedule] {
    [
      try AutomationSchedule(dailyAt: TimeOfDay(hour: 9, minute: 30), timeZone: "Asia/Ho_Chi_Minh"),
      try AutomationSchedule(
        weeklyOn: 2, at: TimeOfDay(hour: 8, minute: 15), timeZone: "Europe/Berlin"),
      try AutomationSchedule(monthlyOn: 31, at: TimeOfDay(hour: 18, minute: 0), timeZone: "UTC"),
      try AutomationSchedule(
        onceOn: ScheduleDate(year: 2026, month: 12, day: 20), at: TimeOfDay(hour: 6, minute: 5),
        timeZone: "Asia/Ho_Chi_Minh"),
      try AutomationSchedule(
        every: 2, .hours, anchorAt: Date(timeIntervalSinceReferenceDate: 900_000),
        timeZone: "Asia/Ho_Chi_Minh"),
    ]
  }

  func testEveryScheduleKindRoundTripsThroughStorage() throws {
    let schedules = try allKinds()
    let data = try JSONEncoder().encode(schedules)

    let decoded = try JSONDecoder().decode([AutomationSchedule].self, from: data)

    XCTAssertEqual(decoded, schedules)
  }

  func testStoredShapeKeepsTheTimeZoneAndVersion() throws {
    let schedule = try AutomationSchedule(
      dailyAt: TimeOfDay(hour: 9, minute: 30), timeZone: "Asia/Ho_Chi_Minh")
    let object =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(schedule)) as? [String: Any]

    XCTAssertEqual(object?["version"] as? Int, 1)
    XCTAssertEqual(object?["kind"] as? String, "daily")
    XCTAssertEqual(object?["timeZone"] as? String, "Asia/Ho_Chi_Minh")
  }

  func testDecodingRejectsAnUnknownKind() {
    let json = Data(#"{"version":1,"kind":"cron","timeZone":"UTC"}"#.utf8)

    XCTAssertThrowsError(try JSONDecoder().decode(AutomationSchedule.self, from: json)) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidSchedule)
    }
  }

  func testDecodingRejectsAnInvalidTimeZone() {
    let json = Data(
      #"{"version":1,"kind":"daily","timeZone":"Mars/Olympus","time":{"hour":9,"minute":0}}"#.utf8)

    XCTAssertThrowsError(try JSONDecoder().decode(AutomationSchedule.self, from: json)) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidTimeZone)
    }
  }

  func testDecodingRejectsAnInvalidTime() {
    let json = Data(
      #"{"version":1,"kind":"daily","timeZone":"UTC","time":{"hour":25,"minute":0}}"#.utf8)

    XCTAssertThrowsError(try JSONDecoder().decode(AutomationSchedule.self, from: json)) { error in
      XCTAssertEqual(error as? AutomationScheduleError, .invalidTime)
    }
  }
}
