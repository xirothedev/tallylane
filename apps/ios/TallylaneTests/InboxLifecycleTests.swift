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

  func testInvalidatedItemStaysForReviewAndOrdersAfterActionableOnes() {
    let store = PrototypeStore()

    XCTAssertTrue(store.setInboxOutcome(.invalidated, id: "rent-proposal"))

    XCTAssertNotNil(store.inboxItem("rent-proposal"))
    XCTAssertEqual(InboxOrdering.ordered(store.inbox).last?.id, "rent-proposal")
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
