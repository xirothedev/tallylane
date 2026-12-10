import Foundation
import XCTest

@testable import TallylanePrototype

final class ConversationSectionsTests: XCTestCase {
  func testNewExchangeAfterThirtyMinutesRecapsOnlyPreviousSection() throws {
    let start = Date(timeIntervalSince1970: 1_000)
    var sections = ConversationSections()
    XCTAssertNil(sections.recordExchange("Yêu cầu một", at: start))
    XCTAssertNil(sections.recordExchange("Yêu cầu hai", at: start.addingTimeInterval(1_799)))
    let recap = try XCTUnwrap(
      sections.recordExchange("Yêu cầu ba", at: start.addingTimeInterval(3_599)))
    XCTAssertEqual(recap.excerpts, ["Yêu cầu một", "Yêu cầu hai"])
    XCTAssertFalse(recap.omittedEarlier)
    let next = try XCTUnwrap(
      sections.recordExchange("Yêu cầu bốn", at: start.addingTimeInterval(5_399)))
    XCTAssertEqual(next.excerpts, ["Yêu cầu ba"])
  }

  func testAgentActivityResetsIdleWindowAndClockRegressionDoesNotRewind() {
    let start = Date(timeIntervalSince1970: 1_000)
    var sections = ConversationSections()
    XCTAssertNil(sections.recordExchange("Một", at: start))
    sections.recordActivity(at: start.addingTimeInterval(1_000))
    sections.recordActivity(at: start.addingTimeInterval(100))
    XCTAssertNil(sections.recordExchange("Hai", at: start.addingTimeInterval(2_799)))
    XCTAssertNotNil(sections.recordExchange("Ba", at: start.addingTimeInterval(4_599)))
  }

  func testRecapShowsRecentBoundedExcerptsAndReportsOmissions() throws {
    let start = Date(timeIntervalSince1970: 1_000)
    var sections = ConversationSections()
    for index in 0..<4 {
      XCTAssertNil(
        sections.recordExchange("Tin \(index)", at: start.addingTimeInterval(Double(index))))
    }
    let recap = try XCTUnwrap(sections.recordExchange("Mới", at: start.addingTimeInterval(1_803)))
    XCTAssertEqual(recap.excerpts, ["Tin 1", "Tin 2", "Tin 3"])
    XCTAssertTrue(recap.omittedEarlier)
  }

  func testLongRequestIsExplicitlyShortenedInRecap() throws {
    let start = Date(timeIntervalSince1970: 1_000)
    var sections = ConversationSections()
    XCTAssertNil(sections.recordExchange(String(repeating: "a", count: 161), at: start))
    let recap = try XCTUnwrap(sections.recordExchange("Mới", at: start.addingTimeInterval(1_800)))
    XCTAssertEqual(recap.excerpts.first, String(repeating: "a", count: 160) + "…")
    XCTAssertTrue(recap.omittedEarlier)
  }
}
