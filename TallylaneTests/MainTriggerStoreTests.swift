import XCTest

@testable import TallylanePrototype

@MainActor
final class MainTriggerStoreTests: XCTestCase {
  func testUrgentNoticeDoesNotInterruptWorkOrResolveQueueWhenRead() async {
    let store = PrototypeStore()
    XCTAssertTrue(store.beginMainWork(group: "active"))
    XCTAssertTrue(
      store.enqueueMainTrigger(
        id: "trigger-rent", group: "rent", kind: .importantAndUrgent,
        inboxID: "rent-proposal", requiresReview: true))
    XCTAssertEqual(store.urgentNotice?.inboxID, "rent-proposal")
    XCTAssertNil(store.nextMainTrigger)
    XCTAssertEqual(store.queuedMainTriggers.map(\.id), ["trigger-rent"])
    store.markRead("rent-proposal")
    store.acknowledgeUrgentNotice(id: "trigger-rent")
    XCTAssertNil(store.urgentNotice)
    XCTAssertEqual(store.queuedMainTriggers.map(\.id), ["trigger-rent"])
    XCTAssertTrue(store.finishMainWork(group: "active"))
    XCTAssertEqual(store.nextMainTrigger?.id, "trigger-rent")
    store.resolveMainTrigger(id: "trigger-rent")
    XCTAssertTrue(store.queuedMainTriggers.isEmpty)
  }

  func testOnlyEligibleTriggersAndValidReviewLinksCanBeQueued() async {
    let store = PrototypeStore()
    XCTAssertFalse(
      store.enqueueMainTrigger(
        id: "ordinary", group: "general", kind: .ordinary, inboxID: nil, requiresReview: false))
    XCTAssertFalse(
      store.enqueueMainTrigger(
        id: "urgent", group: "general", kind: .importantAndUrgent, inboxID: nil,
        requiresReview: false))
    XCTAssertFalse(
      store.enqueueMainTrigger(
        id: "review", group: "general", kind: .agentOnly, inboxID: "missing", requiresReview: true))
    XCTAssertTrue(
      store.enqueueMainTrigger(
        id: "agent", group: "general", kind: .agentOnly, inboxID: nil, requiresReview: false))
    XCTAssertFalse(
      store.enqueueMainTrigger(
        id: "agent", group: "general", kind: .agentOnly, inboxID: nil, requiresReview: false))
    XCTAssertNil(store.urgentNotice)
    XCTAssertEqual(store.queuedMainTriggers.count, 1)
  }

  func testDismissingLinkedInboxItemResolvesOnlyItsQueuedTrigger() async {
    let store = PrototypeStore()
    XCTAssertTrue(store.beginMainWork(group: "active"))
    XCTAssertTrue(
      store.enqueueMainTrigger(
        id: "trigger-rent", group: "rent", kind: .importantAndUrgent,
        inboxID: "rent-proposal", requiresReview: true))
    XCTAssertTrue(
      store.enqueueMainTrigger(
        id: "trigger-review", group: "review", kind: .agentOnly,
        inboxID: "review-item", requiresReview: true))
    XCTAssertNotNil(store.urgentNotice)
    store.dismissInbox("rent-proposal")
    XCTAssertEqual(store.queuedMainTriggers.map(\.id), ["trigger-review"])
    XCTAssertNil(store.urgentNotice)
    XCTAssertNil(store.inboxForMainTrigger(id: "trigger-rent"))
    XCTAssertEqual(store.inboxForMainTrigger(id: "trigger-review")?.id, "review-item")
    XCTAssertTrue(store.finishMainWork(group: "active"))
  }
}
