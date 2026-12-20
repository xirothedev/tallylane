import XCTest

@testable import TallylanePrototype

@MainActor
final class PrototypeStoreTests: XCTestCase {
  func testInboxReadStateCanBeMarkedUnreadWithoutRemovingTheItem() {
    let store = PrototypeStore()
    store.markRead("rent-proposal")
    XCTAssertEqual(store.inboxItem("rent-proposal")?.isRead, true)
    store.markUnread("rent-proposal")
    XCTAssertEqual(store.inboxItem("rent-proposal")?.isRead, false)
    XCTAssertNotNil(store.inboxItem("rent-proposal"))
  }

  func testApprovalIsRequiredAndMockRunKeepsItsSourcesWithoutDuplicates() async throws {
    let store = PrototypeStore()
    store.mockRun("rent-draft")
    XCTAssertNil(store.inboxItem("mock-run-rent-draft"))
    XCTAssertEqual(store.feedbackKey, "feedback.approvalRequired")

    store.approve("rent-draft")
    XCTAssertEqual(store.item("rent-draft")?.status, .approvedDemo)
    store.mockRun("rent-draft")
    store.mockRun("rent-draft")
    let result = try XCTUnwrap(store.inboxItem("mock-run-rent-draft"))
    XCTAssertEqual(result.sourceIDs, PrototypeFixtures.rentSources)
    XCTAssertEqual(result.workID, "rent-draft")
    XCTAssertEqual(store.inbox.filter { $0.id == result.id }.count, 1)
  }

  func testMissingSourcesOrScheduleCannotBeApprovedOrRun() async {
    let store = PrototypeStore()
    store.approve("source-review")
    XCTAssertEqual(store.item("source-review")?.status, .draft)
    XCTAssertEqual(store.feedbackKey, "draft.missing")
    store.togglePause("subscriptions")
    store.mockRun("subscriptions")
    XCTAssertNil(store.inboxItem("mock-run-subscriptions"))
    XCTAssertEqual(store.feedbackKey, "draft.missing")
  }

  func testEditingAnApprovedDraftRequiresApprovalAgain() async {
    let store = PrototypeStore()
    store.approve("rent-draft")
    XCTAssertTrue(
      store.editDraft("rent-draft", title: "Sample review", schedule: "Friday (sample)"))
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
    store.mockRun("rent-draft")
    XCTAssertNil(store.inboxItem("mock-run-rent-draft"))
    XCTAssertFalse(store.editDraft("rent-draft", title: "  ", schedule: ""))
    XCTAssertEqual(store.item("rent-draft")?.customTitle, "Sample review")
  }

  func testAcceptingSuggestionPreservesIdentityAndDoesNotApproveAutomation() async throws {
    let store = PrototypeStore()
    let original = try XCTUnwrap(store.item("review-category"))
    XCTAssertFalse(store.visibleWork.contains { $0.id == original.id })
    XCTAssertEqual(store.inboxItem("review-item")?.workID, original.id)
    store.acceptSuggestion(original.id)
    store.acceptSuggestion(original.id)
    let accepted = try XCTUnwrap(store.item(original.id))
    XCTAssertEqual(accepted.section, .tasks)
    XCTAssertEqual(accepted.status, .todo)
    XCTAssertEqual(accepted.sourceIDs, original.sourceIDs)
    XCTAssertEqual(accepted.originInboxID, original.originInboxID)
    XCTAssertEqual(store.work.filter { $0.id == original.id }.count, 1)
    XCTAssertTrue(store.visibleWork.contains { $0.id == original.id })
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
  }

  func testEverySuggestionIsReachableInInboxAndDismissalDoesNotChangeOtherWork() async {
    let store = PrototypeStore()
    for suggestion in store.items(in: .suggested) {
      XCTAssertTrue(store.inbox.contains { $0.workID == suggestion.id }, suggestion.id)
    }
    store.dismissInbox("suggestion-cash")
    XCTAssertNil(store.item("review-cash"))
    XCTAssertNil(store.inboxItem("suggestion-cash"))
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
    store.acceptSuggestion("review-recurring")
    store.dismissInbox("suggestion-recurring")
    XCTAssertEqual(store.item("review-recurring")?.status, .todo)
  }

  func testReadingRatingAndDismissingInboxDoNotCompleteOrApproveWork() async {
    let store = PrototypeStore()
    store.markRead("rent-proposal")
    store.rate("rent-proposal", helpful: false)
    XCTAssertEqual(store.inboxItem("rent-proposal")?.isRead, true)
    XCTAssertEqual(store.inboxItem("rent-proposal")?.isHelpful, false)
    store.dismissInbox("rent-proposal")
    XCTAssertNil(store.inboxItem("rent-proposal"))
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
    XCTAssertEqual(store.item("check-source")?.status, .todo)
  }

  func testInboxDraftAndTaskRetainOriginAndAreIdempotent() async throws {
    let store = PrototypeStore()
    let draftID = try XCTUnwrap(store.draftFromInbox("spending-finding"))
    XCTAssertEqual(store.draftFromInbox("spending-finding"), draftID)
    XCTAssertEqual(store.item(draftID)?.originInboxID, "spending-finding")
    XCTAssertEqual(store.item(draftID)?.status, .awaitingApproval)
    let taskID = try XCTUnwrap(store.taskFromInbox("spending-finding"))
    XCTAssertEqual(store.taskFromInbox("spending-finding"), taskID)
    XCTAssertEqual(store.item(taskID)?.sourceIDs, PrototypeFixtures.rentSources)
    XCTAssertEqual(store.item(taskID)?.section, .tasks)
    XCTAssertEqual(store.work.filter { $0.id == taskID }.count, 1)
  }

  func testTaskCompletionAndPauseCannotChangeUnrelatedDrafts() async {
    let store = PrototypeStore()
    store.toggleTask("check-source")
    XCTAssertEqual(store.item("check-source")?.status, .completed)
    store.toggleTask("rent-draft")
    store.togglePause("rent-draft")
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
    store.togglePause("weekly-check")
    XCTAssertEqual(store.item("weekly-check")?.status, .paused)
  }

  func testChatIsScriptedDraftOnlyAndNewSessionDoesNotPersistApproval() async {
    let store = PrototypeStore()
    XCTAssertFalse(store.send("   "))
    XCTAssertTrue(store.send("A synthetic request"))
    XCTAssertTrue(store.send("Another synthetic request"))
    XCTAssertEqual(store.messages.count, 4)
    XCTAssertEqual(store.work.filter { $0.id == "chat-draft" }.count, 1)
    XCTAssertEqual(store.item("chat-draft")?.status, .draft)
    store.approve("chat-draft")
    let nextSession = PrototypeStore()
    XCTAssertNil(nextSession.item("chat-draft"))
    XCTAssertEqual(nextSession.item("rent-draft")?.status, .awaitingApproval)
    XCTAssertEqual(store.messages.count, 4)
  }

  func testFailureAndEmptyScenariosAreRecoverableWithoutRealStorage() async {
    let store = PrototypeStore()
    store.load(.failure)
    XCTAssertFalse(store.send("Synthetic request"))
    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertTrue(store.work.isEmpty)
    store.load(.samples)
    XCTAssertEqual(store.work.count, PrototypeFixtures.work.count)
    XCTAssertEqual(store.sources.count, PrototypeFixtures.sources.count)
    store.load(.empty)
    XCTAssertTrue(store.work.isEmpty)
    XCTAssertTrue(store.inbox.isEmpty)
    XCTAssertTrue(store.sources.isEmpty)
  }

  func testFixtureReferencesAreResolvableAndFullSectionsExceedPreviewLimit() async {
    let store = PrototypeStore()
    let sourceIDs = Set(PrototypeFixtures.sources.map(\.id))
    XCTAssertEqual(sourceIDs.count, PrototypeFixtures.sources.count)
    for section in WorkSection.allCases { XCTAssertGreaterThan(store.items(in: section).count, 3) }
    for item in store.work { XCTAssertTrue(Set(item.sourceIDs).isSubset(of: sourceIDs), item.id) }
    for item in store.inbox { XCTAssertTrue(Set(item.sourceIDs).isSubset(of: sourceIDs), item.id) }
    XCTAssertTrue(PrototypeFixtures.sources.allSatisfy { $0.amountVND > 0 })
  }

  func testInboxTaskBadgesReflectLinkedTaskNotReadOrAutomationState() async throws {
    let store = PrototypeStore()
    let todo = try XCTUnwrap(store.inboxItem("task-check"))
    let progress = try XCTUnwrap(store.inboxItem("task-period"))
    let done = try XCTUnwrap(store.inboxItem("task-draft"))
    XCTAssertEqual(store.taskBadge(for: todo), .notStarted)
    XCTAssertEqual(store.taskBadge(for: progress), .inProgress)
    XCTAssertEqual(store.taskBadge(for: done), .completed)
    XCTAssertNil(store.taskBadge(for: try XCTUnwrap(store.inboxItem("rent-proposal"))))
    XCTAssertNil(store.taskBadge(for: try XCTUnwrap(store.inboxItem("spending-finding"))))
    store.markRead(todo.id)
    XCTAssertEqual(store.taskBadge(for: try XCTUnwrap(store.inboxItem(todo.id))), .notStarted)
    store.toggleTask("check-source")
    XCTAssertEqual(store.taskBadge(for: try XCTUnwrap(store.inboxItem(todo.id))), .completed)
    XCTAssertNil(PrototypeTaskBadge(section: .automations, status: .completed))
    XCTAssertNil(PrototypeTaskBadge(section: .suggested, status: .suggested))
    XCTAssertEqual(
      Set([
        PrototypeTaskBadge.notStarted.symbol, PrototypeTaskBadge.inProgress.symbol,
        PrototypeTaskBadge.completed.symbol,
      ]).count, 3)
  }

  func testPublicationAgeUsesLocalCalendarDaysAndRejectsFutureOrMissing() async throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
    func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
      try XCTUnwrap(
        calendar.date(
          from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute)))
    }
    let now = try date(2024, 3, 11, 0, 5)
    XCTAssertEqual(
      PublicationAge.calculate(
        publishedAt: now.addingTimeInterval(-30), now: now, calendar: calendar), .justNow)
    XCTAssertEqual(
      PublicationAge.calculate(
        publishedAt: now.addingTimeInterval(-61), now: now, calendar: calendar), .today)
    XCTAssertEqual(
      PublicationAge.calculate(
        publishedAt: try date(2024, 3, 10, 23, 59), now: now, calendar: calendar), .days(1))
    XCTAssertEqual(
      PublicationAge.calculate(
        publishedAt: try date(2024, 3, 9, 12, 0), now: now, calendar: calendar), .days(2))
    XCTAssertEqual(
      PublicationAge.calculate(
        publishedAt: try date(2024, 2, 29, 12, 0), now: now, calendar: calendar), .days(11))
    XCTAssertEqual(
      PublicationAge.calculate(
        publishedAt: try date(2023, 12, 31, 12, 0), now: try date(2024, 1, 1, 12, 0),
        calendar: calendar), .days(1))
    XCTAssertNil(
      PublicationAge.calculate(publishedAt: now.addingTimeInterval(1), now: now, calendar: calendar)
    )
    XCTAssertNil(PublicationAge.calculate(publishedAt: nil, now: now, calendar: calendar))
  }
}

@MainActor
final class ContextChatTests: XCTestCase {
  func testContextsShareConversationAndDraftWithoutReplacingAttachment() async {
    let store = PrototypeStore()
    let general = ChatContext.general
    let left = ChatContext.work("rent-draft")
    let right = ChatContext.inbox("rent-proposal")
    store.setDraft("shared draft", for: general)
    XCTAssertEqual(store.proposeChatAttachment(left), .attached)
    XCTAssertEqual(store.proposeChatAttachment(right), .replacementRequiresConfirmation)
    XCTAssertFalse(store.send("shared draft"))
    XCTAssertEqual(store.draft(for: left), "shared draft")
    XCTAssertEqual(store.chatSession.attachment, left)
    store.resolveChatAttachmentReplacement(accept: true)
    XCTAssertTrue(store.send("shared draft"))
    XCTAssertEqual(store.messages(for: general).count, 2)
    XCTAssertEqual(store.messages(for: left).count, 2)
    XCTAssertEqual(store.messages(for: right).first?.attachment, right)
    XCTAssertEqual(store.draft(for: general), "")
  }

  func testSamplePromptPreservesDifferentDraftAndMissingContextIsRejected() async {
    let store = PrototypeStore()
    store.setDraft("unfinished", for: .general)
    XCTAssertEqual(store.proposeChatAttachment(.work("missing")), .invalid)
    XCTAssertTrue(store.send("sample prompt"))
    XCTAssertEqual(store.draft(for: .general), "unfinished")
    XCTAssertEqual(store.messages.count, 2)
  }

  func testRemovedAttachmentBlocksSendWithoutDiscardingDraft() async {
    let store = PrototypeStore()
    store.setDraft("unfinished", for: .general)
    XCTAssertEqual(store.proposeChatAttachment(.inbox("review-item")), .attached)
    store.dismissInbox("review-item")
    XCTAssertFalse(store.chatAttachmentAvailable)
    XCTAssertFalse(store.send("unfinished"))
    XCTAssertEqual(store.draft(for: .general), "unfinished")
    XCTAssertTrue(store.messages.isEmpty)
    store.removeChatAttachment()
    XCTAssertTrue(store.send("unfinished"))
  }

  func testGeneralSendCreatesOneDraftWithoutActivation() async throws {
    let store = PrototypeStore()
    XCTAssertTrue(store.send("general request"))
    let draft = try XCTUnwrap(store.item("chat-draft"))
    XCTAssertEqual(draft.section, .automations)
    XCTAssertEqual(draft.status, .draft)
    XCTAssertEqual(store.messages.count, 2)
    XCTAssertTrue(store.send("another request"))
    XCTAssertEqual(store.work.filter { $0.id == "chat-draft" }.count, 1)
    XCTAssertEqual(store.item("chat-draft")?.status, .draft)
    store.mockRun("chat-draft")
    XCTAssertNil(store.inboxItem("mock-run-chat-draft"))
    XCTAssertEqual(store.feedbackKey, "feedback.approvalRequired")
  }

  func testItemAttachedSendCreatesSameDraftAndKeepsAttachmentOnTurn() async throws {
    let store = PrototypeStore()
    let context = ChatContext.inbox("rent-proposal")
    XCTAssertEqual(store.proposeChatAttachment(context), .attached)
    XCTAssertTrue(store.send("item request"))
    XCTAssertEqual(store.messages.first?.attachment, context)
    let draft = try XCTUnwrap(store.item("chat-draft"))
    XCTAssertEqual(draft.section, .automations)
    XCTAssertEqual(draft.status, .draft)
    XCTAssertEqual(store.item("rent-draft")?.status, .awaitingApproval)
  }
}
