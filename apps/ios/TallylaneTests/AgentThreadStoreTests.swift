import XCTest

@testable import TallylanePrototype

@MainActor
final class AgentThreadStoreTests: XCTestCase {
  func testCreateThreadKeepsItsOwnSessionAndLeavesParentMessagesUnchanged() throws {
    let store = PrototypeStore()
    XCTAssertTrue(store.send("Yêu cầu nhiều bước"))
    let parentCount = store.messages.count
    let thread = try XCTUnwrap(
      store.createAgentThread(parent: .mainChat, prompt: "Đối soát tiền thuê tháng này"))
    XCTAssertEqual(thread.parent, .mainChat)
    XCTAssertEqual(thread.status, .working)
    XCTAssertEqual(thread.prompt, "Đối soát tiền thuê tháng này")
    XCTAssertEqual(store.messages.count, parentCount)
    XCTAssertTrue(store.agentThreadMessages(id: thread.id).isEmpty)
    store.setAgentThreadDraft("Nháp luồng", id: thread.id)
    XCTAssertEqual(store.agentThreadDraft(id: thread.id), "Nháp luồng")
    XCTAssertEqual(store.draft(for: .general), "")
    XCTAssertTrue(store.sendAgentThread("Bước tiếp theo", id: thread.id))
    XCTAssertEqual(store.agentThreadMessages(id: thread.id).count, 1)
    XCTAssertEqual(store.messages.count, parentCount)
  }

  func testDiscardRemovesAThreadThatNeverReceivedItsFirstReply() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(store.createAgentThread(parent: .mainChat, prompt: "Yêu cầu đổi"))
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("rent-draft")), .bound)
    store.discardAgentThread(thread.id)
    XCTAssertNil(store.agentThread(thread.id))
    XCTAssertTrue(store.agentThreadList().isEmpty)
    XCTAssertTrue(store.threadsBound(to: .work("rent-draft")).isEmpty)
  }

  func testThreadListIsNewestFirstAndFiltersByParent() throws {
    let store = PrototypeStore()
    let first = try XCTUnwrap(
      store.createAgentThread(
        parent: .mainChat, prompt: "Luồng một", at: Date(timeIntervalSince1970: 10)))
    let automation = try XCTUnwrap(
      store.createAgentThread(
        parent: .automation("rent-draft"), prompt: "Luồng automation",
        at: Date(timeIntervalSince1970: 20)))
    let second = try XCTUnwrap(
      store.createAgentThread(
        parent: .mainChat, prompt: "Luồng hai", at: Date(timeIntervalSince1970: 30)))
    XCTAssertEqual(store.agentThreadList().map(\.id), [second.id, automation.id, first.id])
    XCTAssertEqual(store.agentThreadList(parent: .mainChat).map(\.id), [second.id, first.id])
    XCTAssertEqual(
      store.agentThreadList(parent: .automation("rent-draft")).map(\.id), [automation.id])
    XCTAssertNil(store.createAgentThread(parent: .automation("missing"), prompt: "Không hợp lệ"))
    XCTAssertNil(store.createAgentThread(parent: .mainChat, prompt: "   "))
  }

  func testBindingLimitIsThreeItemsPerKindAndLookupWorksBothWays() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(store.createAgentThread(parent: .mainChat, prompt: "Gắn mục"))
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("rent-draft")), .bound)
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("weekly-check")), .bound)
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("subscriptions")), .bound)
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("source-review")), .limitReached)
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .inbox("rent-proposal")), .bound)
    XCTAssertEqual(store.agentThread(thread.id)?.bindings(of: .work).count, 3)
    XCTAssertEqual(store.threadsBound(to: .work("rent-draft")).map(\.id), [thread.id])
    XCTAssertEqual(store.threadsBound(to: .inbox("rent-proposal")).map(\.id), [thread.id])
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("rent-draft")), .alreadyBound)
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("missing")), .unavailable)
  }

  func testDefaultContextSeedsFromBindingAndRemovalDoesNotUnbind() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(store.createAgentThread(parent: .mainChat, prompt: "Ngữ cảnh"))
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("rent-draft")), .bound)
    XCTAssertEqual(store.agentThreadDefaultContext(id: thread.id), .work("rent-draft"))
    XCTAssertEqual(store.agentThreadSession(id: thread.id)?.attachment, .work("rent-draft"))
    XCTAssertEqual(
      store.replaceAgentThreadDefaultContext(id: thread.id, with: .inbox("rent-proposal")),
      .replacementRequiresConfirmation)
    XCTAssertEqual(store.agentThreadDefaultContext(id: thread.id), .work("rent-draft"))
    store.resolveAgentThreadDefaultContextReplacement(id: thread.id, accept: true)
    XCTAssertEqual(store.agentThreadDefaultContext(id: thread.id), .inbox("rent-proposal"))
    XCTAssertEqual(store.agentThread(thread.id)?.bindings.map(\.binding), [.work("rent-draft")])
    store.removeAgentThreadDefaultContext(id: thread.id)
    XCTAssertNil(store.agentThreadDefaultContext(id: thread.id))
    XCTAssertNil(store.agentThreadSession(id: thread.id)?.attachment)
    XCTAssertEqual(store.agentThread(thread.id)?.bindings.map(\.binding), [.work("rent-draft")])
    XCTAssertEqual(
      store.proposeAgentThreadAttachment(.work("rent-draft"), id: thread.id), .attached)
    store.removeAgentThreadAttachment(id: thread.id)
    XCTAssertNil(store.agentThreadSession(id: thread.id)?.attachment)
    XCTAssertEqual(store.agentThread(thread.id)?.bindings.map(\.binding), [.work("rent-draft")])
  }

  func testDeletedBoundItemStaysUnavailableWithoutDroppingTheLookup() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(store.createAgentThread(parent: .mainChat, prompt: "Xóa mục"))
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .inbox("rent-proposal")), .bound)
    store.dismissInbox("rent-proposal")
    let record = try XCTUnwrap(store.agentThread(thread.id)?.bindings.first)
    XCTAssertEqual(record.binding, .inbox("rent-proposal"))
    XCTAssertEqual(record.availability, .unavailable)
    XCTAssertEqual(store.threadsBound(to: .inbox("rent-proposal")).map(\.id), [thread.id])
    XCTAssertEqual(
      store.resolveDeepLink(.inbox("rent-proposal")), .unavailable(.inbox("rent-proposal")))
    XCTAssertEqual(store.resolveDeepLink(.work("rent-draft")), .available(.work("rent-draft")))
    let web = try XCTUnwrap(URL(string: "https://example.com"))
    let ftp = try XCTUnwrap(URL(string: "ftp://example.com"))
    XCTAssertEqual(store.resolveDeepLink(.web(web)), .available(.web(web)))
    XCTAssertEqual(store.resolveDeepLink(.web(ftp)), .invalid)
  }

  func testCompletionDeliversSummaryToParentAndKeepsDetailsInTheThread() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(
      store.createAgentThread(parent: .mainChat, prompt: "Tóm tắt khi xong"))
    XCTAssertTrue(store.sendAgentThread("Chi tiết bước một", id: thread.id))
    XCTAssertTrue(
      store.completeAgentThread(
        id: thread.id, summary: "Đã đối soát xong tiền thuê.", at: Date(timeIntervalSince1970: 50)))
    XCTAssertEqual(store.agentThread(thread.id)?.status, .completed)
    XCTAssertEqual(store.agentThread(thread.id)?.completionSummary, "Đã đối soát xong tiền thuê.")
    XCTAssertEqual(store.agentThreadMessages(id: thread.id).count, 1)
    XCTAssertEqual(store.mainChatThreadCompletions.map(\.threadID), [thread.id])
    XCTAssertEqual(
      store.mainChatThreadCompletions.first?.summary, "Đã đối soát xong tiền thuê.")
    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertFalse(store.completeAgentThread(id: thread.id, summary: "Lần hai"))
  }

  func testTodoUpdatesStayOnTheThreadAndTimelineKeepsInsertionOrder() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(store.createAgentThread(parent: .mainChat, prompt: "Todo"))
    let steps = [
      AgentThreadStep(id: "s1", title: "Thu thập nguồn"),
      AgentThreadStep(id: "s2", title: "Đối chiếu"),
      AgentThreadStep(id: "s3", title: "Tóm tắt"),
    ]
    XCTAssertTrue(store.setAgentThreadTodo(.init(steps: steps), id: thread.id))
    XCTAssertTrue(
      store.updateAgentThreadStep(threadID: thread.id, stepID: "s1", status: .completed))
    XCTAssertEqual(store.agentThread(thread.id)?.todo.steps.first?.status, .completed)
    XCTAssertTrue(store.sendAgentThread("Cập nhật", id: thread.id))
    let actionID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
    let action = ConversationComponent.agentAction(id: actionID, .progress(threadID: thread.id))
    XCTAssertTrue(store.appendAgentThreadComponent(action, id: thread.id))
    let timeline = store.agentThreadTimeline(id: thread.id)
    XCTAssertEqual(timeline.count, 2)
    guard case .message = timeline[0],
      case .component(let component) = timeline[1]
    else { return XCTFail("Expected a message then a standalone component") }
    XCTAssertEqual(component.id, action.id)
  }

  func testStandaloneComponentsAreIndependentTimelineItemsOnMainChat() throws {
    let store = PrototypeStore()
    XCTAssertTrue(store.send("Mở hội thoại"))
    let componentID = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
    let component = ConversationComponent.agentAction(
      id: componentID, .suggestion(title: "Xem giao dịch nháp"))
    XCTAssertTrue(store.appendMainChatComponent(component))
    let timeline = store.mainChatTimeline()
    XCTAssertEqual(timeline.count, 3)
    guard case .component(let last) = timeline.last else {
      return XCTFail("Expected a standalone component after messages")
    }
    XCTAssertEqual(last, component)
    XCTAssertEqual(store.messages.count, 2)
  }

  func testAutomationDeletionRemovesItsThreadsAndUnbindsLookupFromDeletedWork() throws {
    let store = PrototypeStore()
    let thread = try XCTUnwrap(
      store.createAgentThread(parent: .automation("rent-draft"), prompt: "Chạy automation"))
    XCTAssertEqual(store.bindAgentThread(thread.id, to: .work("rent-draft")), .bound)
    XCTAssertTrue(store.deleteAutomation(id: "rent-draft"))
    XCTAssertNil(store.agentThread(thread.id))
    XCTAssertTrue(store.agentThreadList(parent: .automation("rent-draft")).isEmpty)
    XCTAssertTrue(store.threadsBound(to: .work("rent-draft")).isEmpty)
  }

  func testLoadingAScenarioClearsSessionThreads() throws {
    let store = PrototypeStore()
    _ = store.createAgentThread(parent: .mainChat, prompt: "Tạm thời")
    store.load(.samples)
    XCTAssertTrue(store.agentThreadList().isEmpty)
    XCTAssertTrue(store.mainChatThreadCompletions.isEmpty)
  }

  func testClearingMainChatHistoryRemovesMainChatThreadsOnly() throws {
    let store = PrototypeStore()
    let main = try XCTUnwrap(store.createAgentThread(parent: .mainChat, prompt: "Luồng chính"))
    let automation = try XCTUnwrap(
      store.createAgentThread(parent: .automation("rent-draft"), prompt: "Luồng automation"))
    store.clearMainChatHistory()
    XCTAssertNil(store.agentThread(main.id))
    XCTAssertNotNil(store.agentThread(automation.id))
  }
}
