import XCTest

@testable import TallylanePrototype

@MainActor
final class InboxLifecycleTests: XCTestCase {
  private func makeItem(
    id: String, read: Bool, outcome: InboxOutcome, age: TimeInterval
  ) -> PrototypeInboxItem {
    PrototypeInboxItem(
      id: id, kind: .finding, titleKey: "title", bodyKey: "body", sourceIDs: [],
      workID: nil, isRead: read, isHelpful: nil, outcome: outcome,
      publishedAt: Date(timeIntervalSinceReferenceDate: age))
  }

  func testSampleInboxUsesLifecycleOrder() {
    let store = PrototypeStore()
    let ordered = store.orderedInbox.map(\.id)

    XCTAssertEqual(ordered, InboxOrdering.ordered(store.inbox).map(\.id))
    XCTAssertNotEqual(store.inbox.map(\.id), ordered)
    XCTAssertEqual(ordered.first, "task-check")
    XCTAssertGreaterThan(
      ordered.firstIndex(of: "rent-proposal") ?? -1,
      ordered.firstIndex(of: "suggestion-cash") ?? .max)
    XCTAssertGreaterThan(
      ordered.firstIndex(of: "task-draft") ?? -1,
      ordered.firstIndex(of: "review-item") ?? .max)
  }

  func testInboxOrdersActionableThenUnreadThenReadAndNewestFirst() {
    let items = [
      makeItem(id: "read", read: true, outcome: .pending, age: 900),
      makeItem(id: "unread-old", read: false, outcome: .pending, age: 800),
      makeItem(id: "accepted-unread", read: false, outcome: .accepted, age: 950),
      makeItem(id: "unread-new", read: false, outcome: .pending, age: 850),
    ]

    let ordered = InboxOrdering.ordered(items).map { $0.id }

    XCTAssertEqual(ordered, ["unread-new", "unread-old", "read", "accepted-unread"])
  }

  func testReadingAnInboxItemDoesNotResolveIt() {
    let store = PrototypeStore()

    store.markRead("rent-proposal")

    XCTAssertEqual(store.inboxItem("rent-proposal")?.isRead, true)
    XCTAssertEqual(store.inboxItem("rent-proposal")?.outcome, .pending)
  }

  func testIdentityKeyIsStableAcrossSourceOrderAndKindChanges() {
    let first = PrototypeInboxItem(
      id: "one", kind: .finding, titleKey: "t", bodyKey: "b", sourceIDs: ["t2", "t1"],
      workID: nil, isRead: false, isHelpful: nil, publishedAt: nil)
    let sameFinding = PrototypeInboxItem(
      id: "two", kind: .finding, titleKey: "t2", bodyKey: "b2", sourceIDs: ["t1", "t2"],
      workID: nil, isRead: true, isHelpful: nil, publishedAt: nil)
    let review = PrototypeInboxItem(
      id: "three", kind: .review, titleKey: "t", bodyKey: "b", sourceIDs: ["t1", "t2"],
      workID: nil, isRead: false, isHelpful: nil, publishedAt: nil)

    XCTAssertEqual(first.identityKey, sameFinding.identityKey)
    XCTAssertNotEqual(first.identityKey, review.identityKey)
  }

  func testInvalidatedItemStaysForReviewAndOrdersAfterActionableOnes() {
    let store = PrototypeStore()

    XCTAssertTrue(store.setInboxOutcome(.invalidated, id: "rent-proposal"))

    XCTAssertNotNil(store.inboxItem("rent-proposal"))
    XCTAssertEqual(InboxOrdering.ordered(store.inbox).last?.id, "rent-proposal")
  }

  func testNotificationPolicySendsOneNoticePerBatchAndThreePerDay() {
    XCTAssertFalse(ProactiveNotificationPolicy.shouldNotify(batchFindings: 0, sentToday: 0))
    XCTAssertTrue(ProactiveNotificationPolicy.shouldNotify(batchFindings: 2, sentToday: 0))
    XCTAssertFalse(ProactiveNotificationPolicy.shouldNotify(batchFindings: 2, sentToday: 3))
  }

  func testTriggerClassesRouteToChatAndInbox() {
    XCTAssertEqual(ProactiveTriggerClass.urgent.priority, .urgent)
    XCTAssertTrue(ProactiveTriggerClass.urgent.createsInboxItem)
    XCTAssertTrue(ProactiveTriggerClass.urgent.queuesInMainChat)

    XCTAssertTrue(ProactiveTriggerClass.decision.createsInboxItem)
    XCTAssertFalse(ProactiveTriggerClass.decision.queuesInMainChat)

    XCTAssertTrue(ProactiveTriggerClass.progress.queuesInMainChat)
    XCTAssertFalse(ProactiveTriggerClass.progress.createsInboxItem)

    XCTAssertFalse(ProactiveTriggerClass.automationResult.queuesInMainChat)
    XCTAssertFalse(ProactiveTriggerClass.automationResult.createsInboxItem)
    XCTAssertTrue(ProactiveTriggerClass.automationResult.createsInboxItem(hasFinding: true))
  }

  func testTurningAnInboxItemIntoADraftAcceptsIt() {
    let store = PrototypeStore()

    XCTAssertNotNil(store.draftFromInbox("rent-proposal"))

    XCTAssertEqual(store.inboxItem("rent-proposal")?.outcome, .accepted)
  }

  func testInboxShowsOnlyPendingDecisions() {
    let store = PrototypeStore()

    XCTAssertEqual(
      store.pendingInbox.map(\.id),
      [
        "suggestion-cash", "suggestion-recurring", "rent-proposal", "suggestion-coverage",
        "spending-finding", "review-item",
      ])
    XCTAssertTrue(store.dismissedInbox.isEmpty)
  }

  func testDecidingAnItemTakesItOutOfTheInbox() {
    let store = PrototypeStore()

    store.approve("rent-draft")
    store.acceptSuggestion("review-category")
    XCTAssertNotNil(store.taskFromInbox("spending-finding"))
    store.dismissSuggestion("review-cash")

    XCTAssertEqual(store.inboxItem("rent-proposal")?.outcome, .accepted)
    XCTAssertEqual(store.inboxItem("review-item")?.outcome, .accepted)
    XCTAssertEqual(store.inboxItem("spending-finding")?.outcome, .accepted)
    XCTAssertEqual(store.inboxItem("suggestion-cash")?.outcome, .dismissed)
    XCTAssertEqual(
      store.pendingInbox.map(\.id), ["suggestion-recurring", "suggestion-coverage"])
    XCTAssertEqual(store.dismissedInbox.map(\.id), ["suggestion-cash"])
  }

  func testRunResultsAreListedUnderTheirAutomationNewestFirst() {
    let store = PrototypeStore()
    XCTAssertEqual(store.results(forAutomation: "weekly-check").map(\.id), ["sample-result"])

    XCTAssertTrue(store.mockRun("weekly-check"))

    let results = store.results(forAutomation: "weekly-check")
    XCTAssertEqual(results.count, 2)
    XCTAssertEqual(results.last?.id, "sample-result")
    XCTAssertFalse(store.pendingInbox.contains { $0.kind == .result })
    XCTAssertTrue(store.results(forAutomation: "rent-draft").isEmpty)
  }

  func testUpdatedFindingKeepsItsIdentityAndReadState() {
    let store = PrototypeStore()
    store.markRead("rent-proposal")

    XCTAssertTrue(
      store.refreshInbox(
        "rent-proposal", bodyKey: "inbox.mockRun.body", sourceIDs: ["rent-proposal"]))

    XCTAssertEqual(store.inbox.filter { $0.id == "rent-proposal" }.count, 1)
    XCTAssertEqual(store.inboxItem("rent-proposal")?.isRead, true)
    XCTAssertEqual(store.inboxItem("rent-proposal")?.outcome, .pending)
  }
}
