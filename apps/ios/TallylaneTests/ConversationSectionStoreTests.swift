import Foundation
import XCTest

@testable import TallylanePrototype

@MainActor
final class ConversationSectionStoreTests: XCTestCase {
  func testMainChatAddsExtractiveRecapAtIdleBoundary() async {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    XCTAssertTrue(store.send("Yêu cầu trước", at: start))
    XCTAssertTrue(store.send("Yêu cầu mới", at: start.addingTimeInterval(1_800)))
    XCTAssertEqual(store.messages.count, 5)
    guard case .sectionRecap(let recap) = store.messages[2].content else {
      return XCTFail("Expected a recap between conversation sections")
    }
    XCTAssertEqual(recap.excerpts, ["Yêu cầu trước"])
  }

  func testAutomationRecapDoesNotIncludeOtherConversations() async {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    XCTAssertTrue(store.send("Chat chính", at: start))
    XCTAssertTrue(store.sendAutomation("Tiền thuê", id: "rent-draft", at: start))
    XCTAssertTrue(store.sendAutomation("Hằng tuần", id: "weekly-check", at: start))
    XCTAssertTrue(
      store.sendAutomation("Tiền thuê sau", id: "rent-draft", at: start.addingTimeInterval(1_800)))
    let messages = store.automationMessages(id: "rent-draft")
    XCTAssertEqual(messages.count, 5)
    guard case .sectionRecap(let recap) = messages[2].content else {
      return XCTFail("Expected an Automation recap")
    }
    XCTAssertEqual(recap.excerpts, ["Tiền thuê"])
    XCTAssertEqual(store.messages.count, 2)
    XCTAssertEqual(store.automationMessages(id: "weekly-check").count, 2)
  }

  func testClearingMainHistoryDoesNotRecapDeletedMessages() async {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    XCTAssertTrue(store.send("Đã xóa", at: start))
    store.clearMainChatHistory()
    XCTAssertTrue(store.send("Sau khi xóa", at: start.addingTimeInterval(1_800)))
    XCTAssertEqual(store.messages.count, 2)
  }

  func testQuestionActivityDelaysTheNextSectionBoundary() async throws {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "when", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.send("Yêu cầu", at: start))
    XCTAssertTrue(store.startQuestions([question], at: start.addingTimeInterval(1_000)))
    XCTAssertTrue(store.selectQuestionOption("week", at: start.addingTimeInterval(1_600)))
    XCTAssertTrue(store.submitQuestions(at: start.addingTimeInterval(1_700)))
    XCTAssertTrue(store.send("Tiếp tục", at: start.addingTimeInterval(3_499)))
    XCTAssertEqual(store.messages.count, 6)
    XCTAssertTrue(store.send("Phần mới", at: start.addingTimeInterval(5_299)))
    guard case .sectionRecap(let recap) = store.messages[6].content else {
      return XCTFail("Expected a recap after the full idle interval")
    }
    XCTAssertTrue(recap.excerpts.contains { $0.contains("Hằng tuần") })
  }

  func testNewQuestionAfterIdleStartsWithPreviousRequests() async throws {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "when", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.send("Trước đó", at: start))
    XCTAssertTrue(store.startQuestions([question], at: start.addingTimeInterval(1_800)))
    XCTAssertEqual(store.messages.count, 3)
    guard case .sectionRecap(let recap) = store.messages[2].content else {
      return XCTFail("Expected previous requests before the new question")
    }
    XCTAssertEqual(recap.excerpts, ["Trước đó"])
  }
}
