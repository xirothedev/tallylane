import XCTest

@testable import TallylanePrototype

@MainActor
final class AutomationConversationTests: XCTestCase {
  func testAutomationConversationsKeepSeparateMessagesAndDrafts() async {
    let store = PrototypeStore()
    store.setDraft("Bản nháp chính", for: .general)
    store.setAutomationDraft("Bản nháp tiền thuê", id: "rent-draft")
    XCTAssertTrue(store.sendAutomation("Câu hỏi tiền thuê", id: "rent-draft"))
    XCTAssertTrue(store.sendAutomation("Câu hỏi hằng tuần", id: "weekly-check"))

    XCTAssertEqual(store.messages.count, 0)
    XCTAssertEqual(store.draft(for: .general), "Bản nháp chính")
    XCTAssertEqual(store.automationDraft(id: "rent-draft"), "Bản nháp tiền thuê")
    XCTAssertEqual(store.automationMessages(id: "rent-draft").count, 2)
    XCTAssertEqual(store.automationMessages(id: "weekly-check").count, 2)
    guard case .user(let first) = store.automationMessages(id: "rent-draft")[0].content,
      case .user(let second) = store.automationMessages(id: "weekly-check")[0].content
    else { return XCTFail("Expected a user message in each Automation conversation") }
    XCTAssertEqual(first, "Câu hỏi tiền thuê")
    XCTAssertEqual(second, "Câu hỏi hằng tuần")
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
    XCTAssertNil(store.item("chat-draft"))
  }

  func testAutomationSampleSendAfterAttachmentProposal() async {
    // Mirrors the automation chat opening: propose the work context, then send a sample.
    let store = PrototypeStore()
    XCTAssertEqual(
      store.proposeAutomationAttachment(.work("rent-draft"), id: "rent-draft"), .attached)
    XCTAssertTrue(store.sendAutomation("Mẫu", id: "rent-draft"))
    XCTAssertEqual(store.automationMessages(id: "rent-draft").count, 2)
    XCTAssertNil(store.automationSession(id: "rent-draft")?.attachment)
    XCTAssertTrue(store.messages.isEmpty)
  }

  func testInvalidAutomationCannotGetConversation() async {
    let store = PrototypeStore()
    XCTAssertFalse(store.sendAutomation("Nội dung", id: "check-source"))
    XCTAssertFalse(store.sendAutomation("Nội dung", id: "missing"))
    XCTAssertTrue(store.automationMessages(id: "check-source").isEmpty)
    XCTAssertTrue(store.messages.isEmpty)
  }

  func testInvalidSendPreservesAutomationDraftAndHistory() async {
    let store = PrototypeStore()
    store.setAutomationDraft("Bản nháp chưa gửi", id: "rent-draft")
    XCTAssertFalse(store.sendAutomation(String(repeating: "a", count: 2_001), id: "rent-draft"))
    XCTAssertEqual(store.feedbackKey, "chat.tooLong")
    store.setChatCompositionActive(true)
    XCTAssertFalse(store.sendAutomation("Tin nhắn", id: "rent-draft"))
    XCTAssertEqual(store.automationDraft(id: "rent-draft"), "Bản nháp chưa gửi")
    XCTAssertTrue(store.automationMessages(id: "rent-draft").isEmpty)
  }

  func testAutomationConversationSpansApprovalAndMockRun() async {
    let store = PrototypeStore()
    XCTAssertTrue(store.sendAutomation("Trước khi duyệt", id: "rent-draft"))
    store.approve("rent-draft")
    store.mockRun("rent-draft")
    XCTAssertNotNil(store.inboxItem("mock-run-rent-draft"))
    XCTAssertTrue(store.sendAutomation("Sau lần chạy mẫu", id: "rent-draft"))
    XCTAssertEqual(store.automationMessages(id: "rent-draft").count, 4)
    XCTAssertTrue(store.messages.isEmpty)
  }

  func testAutomationAttachmentIsIndependentAndRequiresReplacementApproval() async {
    let store = PrototypeStore()
    let current = ChatContext.work("rent-draft")
    let inbox = ChatContext.inbox("rent-proposal")
    XCTAssertEqual(store.proposeAutomationAttachment(current, id: "rent-draft"), .attached)
    XCTAssertEqual(
      store.proposeAutomationAttachment(inbox, id: "rent-draft"), .replacementRequiresConfirmation)
    XCTAssertNil(store.chatSession.attachment)
    XCTAssertFalse(store.sendAutomation("Hỏi", id: "rent-draft"))
    store.resolveAutomationAttachment(accept: true, id: "rent-draft")
    XCTAssertTrue(store.sendAutomation("Hỏi", id: "rent-draft"))
    XCTAssertEqual(store.automationMessages(id: "rent-draft").first?.attachment, inbox)
    XCTAssertNil(store.automationSession(id: "rent-draft")?.attachment)
    XCTAssertNil(store.chatSession.attachment)
  }

  func testUnavailableAutomationAttachmentDoesNotDiscardDraft() async {
    let store = PrototypeStore()
    store.setAutomationDraft("Bản nháp", id: "rent-draft")
    XCTAssertEqual(
      store.proposeAutomationAttachment(.inbox("review-item"), id: "rent-draft"), .attached)
    store.dismissInbox("review-item")
    XCTAssertFalse(store.automationAttachmentAvailable(id: "rent-draft"))
    XCTAssertFalse(store.sendAutomation("Bản nháp", id: "rent-draft"))
    XCTAssertEqual(store.automationDraft(id: "rent-draft"), "Bản nháp")
    store.removeAutomationAttachment(id: "rent-draft")
    XCTAssertTrue(store.sendAutomation("Bản nháp", id: "rent-draft"))
  }

  func testQuestionsAndAnswersStayInTheirAutomationConversation() async throws {
    let store = PrototypeStore()
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.startQuestions([question], automationID: "rent-draft"))
    XCTAssertNil(store.questions(forAutomation: nil))
    XCTAssertNil(store.questions(forAutomation: "weekly-check"))
    XCTAssertTrue(store.selectQuestionOption("week", automationID: "rent-draft"))
    XCTAssertTrue(store.submitQuestions(automationID: "rent-draft"))
    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertTrue(store.automationMessages(id: "weekly-check").isEmpty)
    let messages = store.automationMessages(id: "rent-draft")
    XCTAssertEqual(messages.count, 2)
    guard case .questionAnswers(let answers) = messages[0].content,
      case .automationReply = messages[1].content
    else { return XCTFail("Expected an Automation Q&A summary and sample reply") }
    XCTAssertEqual(answers.first?.answers, ["Hằng tuần"])
  }

  func testClosingAutomationQuestionPreservesItsDraftWithoutSending() async throws {
    let store = PrototypeStore()
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    store.setAutomationDraft("Bản nháp", id: "rent-draft")
    XCTAssertTrue(store.startQuestions([question], automationID: "rent-draft"))
    XCTAssertTrue(store.closeQuestions(automationID: "rent-draft"))
    XCTAssertNil(store.questions(forAutomation: "rent-draft"))
    XCTAssertTrue(store.automationMessages(id: "rent-draft").isEmpty)
    XCTAssertEqual(store.automationDraft(id: "rent-draft"), "Bản nháp")
  }

  func testClearingMainHistoryKeepsAutomationAndUnsentDraft() async {
    let store = PrototypeStore()
    XCTAssertTrue(store.send("Nội dung chính"))
    XCTAssertTrue(store.sendAutomation("Nội dung công việc", id: "rent-draft"))
    store.setDraft("Bản nháp chưa gửi", for: .general)
    store.clearMainChatHistory()

    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertTrue(store.chatSession.turns.isEmpty)
    XCTAssertEqual(store.draft(for: .general), "Bản nháp chưa gửi")
    XCTAssertEqual(store.automationMessages(id: "rent-draft").count, 2)
    XCTAssertNotNil(store.item("chat-draft"))
  }
}
