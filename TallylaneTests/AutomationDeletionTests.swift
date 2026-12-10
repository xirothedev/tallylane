import Foundation
import XCTest

@testable import TallylanePrototype

@MainActor
final class AutomationDeletionTests: XCTestCase {
  func testDeletingAutomationRemovesItsConversationAndKeepsReferenceOnly() async {
    let store = PrototypeStore()
    store.setAutomationDraft("Bản nháp", id: "rent-draft")
    XCTAssertTrue(store.sendAutomation("Nội dung", id: "rent-draft"))
    let time = Date(timeIntervalSince1970: 1_000)
    XCTAssertTrue(store.deleteAutomation(id: "rent-draft", at: time))

    XCTAssertNil(store.item("rent-draft"))
    XCTAssertTrue(store.automationMessages(id: "rent-draft").isEmpty)
    XCTAssertEqual(
      store.automationReference(id: "rent-draft"),
      .init(
        id: "rent-draft", titleKey: "fixture.rent.title", customTitle: nil,
        deletedAt: time))
    XCTAssertFalse(store.sendAutomation("Sau khi xóa", id: "rent-draft"))
    XCTAssertFalse(store.deleteAutomation(id: "rent-draft", at: time))
  }

  func testDeletingAutomationDoesNotDeleteMainChatOrOtherAutomations() async {
    let store = PrototypeStore()
    XCTAssertTrue(store.send("Nội dung chính"))
    XCTAssertTrue(store.sendAutomation("Nội dung khác", id: "weekly-check"))
    XCTAssertTrue(store.deleteAutomation(id: "rent-draft"))
    XCTAssertEqual(store.messages.count, 2)
    XCTAssertEqual(store.automationMessages(id: "weekly-check").count, 2)
  }

  func testDeletedAutomationAttachmentBecomesUnavailable() async {
    let store = PrototypeStore()
    XCTAssertEqual(
      store.proposeAutomationAttachment(.inbox("rent-proposal"), id: "rent-draft"), .attached)
    XCTAssertTrue(store.deleteAutomation(id: "rent-draft"))
    XCTAssertFalse(store.automationAttachmentAvailable(id: "rent-draft"))
  }
}
