import Foundation
import XCTest

@testable import TallylanePrototype

final class ChatVisitPolicyTests: XCTestCase {
  func testDailyGreetingUsesDeviceCalendarDayAndAppearsOnce() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 7 * 60 * 60) ?? .gmt
    let first = Date(timeIntervalSince1970: 1_704_042_000)
    var visits = ChatVisitPolicy()
    XCTAssertEqual(visits.visit(at: first, calendar: calendar)?.kind, .day)
    XCTAssertNil(visits.visit(at: first.addingTimeInterval(60), calendar: calendar))
    guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: first) else {
      return XCTFail("calendar could not add one day")
    }
    XCTAssertEqual(visits.visit(at: tomorrow, calendar: calendar)?.kind, .day)
  }

  func testUnfinishedOfferWaitsThirtyMinutes() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let start = Date(timeIntervalSince1970: 1_000)
    var visits = ChatVisitPolicy()
    let id = visits.markUnfinished(at: start)
    let first = visits.visit(at: start.addingTimeInterval(1_799), calendar: calendar)
    XCTAssertEqual(first?.kind, .day)
    XCTAssertNil(first?.continuationID)
    let offer = visits.visit(at: start.addingTimeInterval(1_800), calendar: calendar)
    XCTAssertEqual(offer?.kind, .unfinished)
    XCTAssertEqual(offer?.continuationID, id)
    XCTAssertNil(visits.visit(at: start.addingTimeInterval(1_801), calendar: calendar))
  }

  func testNewDayGreetingCanIncludeUnfinishedOffer() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let beforeMidnight = try XCTUnwrap(
      calendar.date(
        from: DateComponents(
          year: 2026, month: 12, day: 9, hour: 23, minute: 45)))
    var visits = ChatVisitPolicy(lastGreeting: beforeMidnight)
    let id = visits.markUnfinished(at: beforeMidnight)
    let greeting = visits.visit(at: beforeMidnight.addingTimeInterval(1_800), calendar: calendar)
    XCTAssertEqual(greeting?.kind, .dayAndUnfinished)
    XCTAssertEqual(greeting?.continuationID, id)
  }

  func testStaleOfferCannotResumeNewUnfinishedWork() {
    var visits = ChatVisitPolicy()
    let start = Date(timeIntervalSince1970: 1_000)
    let old = visits.markUnfinished(at: start)
    let current = visits.markUnfinished(at: start.addingTimeInterval(1))
    XCTAssertFalse(visits.consumeContinuation(id: old))
    XCTAssertFalse(visits.consumeContinuation(id: current))
    _ = visits.visit(
      at: start.addingTimeInterval(1_801), calendar: Calendar(identifier: .gregorian))
    XCTAssertTrue(visits.consumeContinuation(id: current))
    XCTAssertFalse(visits.consumeContinuation(id: current))
  }
}
