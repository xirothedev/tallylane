import XCTest

@testable import TallylanePrototype

final class ConversationQueueTests: XCTestCase {
  func testBusyAgentDoesNotStartAnotherGroupOrRemoveTheTrigger() {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.beginWork(group: "utilities"))
    XCTAssertTrue(queue.enqueue(id: "review-rent", group: "rent"))
    XCTAssertNil(queue.nextReady())
    XCTAssertFalse(queue.beginWork(group: "rent"))
    XCTAssertTrue(queue.finishWork(group: "utilities"))
    XCTAssertEqual(queue.nextReady()?.id, "review-rent")
    XCTAssertEqual(queue.nextReady()?.id, "review-rent")
    queue.resolve(id: "review-rent")
    XCTAssertNil(queue.nextReady())
  }

  func testIdleAgentCanStartImmediatelyAndWrongGroupCannotFinishWork() {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.enqueue(id: "review-rent", group: "rent"))
    XCTAssertEqual(queue.nextReady()?.id, "review-rent")
    XCTAssertTrue(queue.beginWork(group: "rent"))
    XCTAssertFalse(queue.finishWork(group: "utilities"))
    XCTAssertNil(queue.nextReady())
    XCTAssertTrue(queue.finishWork(group: "rent"))
    XCTAssertEqual(queue.nextReady()?.id, "review-rent")
  }

  func testResolvedTriggerIsNotDeliveredAndDoesNotRemoveOtherTriggers() {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.enqueue(id: "resolved", group: "rent"))
    XCTAssertTrue(queue.enqueue(id: "pending", group: "utilities"))
    queue.resolve(id: "resolved")
    XCTAssertEqual(queue.nextReady()?.id, "pending")
    queue.resolve(id: "pending")
    XCTAssertNil(queue.nextReady())
  }

  func testUrgentTriggersWaitAheadOfEarlierNormalTriggers() {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.enqueue(id: "normal", group: "rent"))
    XCTAssertTrue(queue.enqueue(id: "urgent", group: "security", priority: .urgent))
    XCTAssertTrue(queue.enqueue(id: "progress", group: "report", priority: .progress))

    XCTAssertEqual(queue.nextReady()?.id, "urgent")
    queue.resolve(id: "urgent")
    XCTAssertEqual(queue.nextReady()?.id, "normal")
  }

  func testDiscardingNoLongerApplicableTriggersDoesNotDeliverThem() {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.enqueue(id: "resolved", group: "rent"))
    XCTAssertTrue(queue.enqueue(id: "pending", group: "utilities"))

    queue.discardResolved { $0.id == "resolved" }

    XCTAssertEqual(queue.nextReady()?.id, "pending")
    XCTAssertEqual(queue.queuedItems.count, 1)
  }

  func testRecheckingDropsStaleTriggersBeforeDelivery() {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.enqueue(id: "stale", group: "rent"))
    XCTAssertTrue(queue.enqueue(id: "fresh", group: "utilities"))

    let ready = queue.nextReady(rechecking: { $0.id == "fresh" })

    XCTAssertEqual(ready?.id, "fresh")
    XCTAssertEqual(queue.queuedItems.count, 1)
  }

  func testDuplicateAndEmptyTriggerIdentitiesAreRejected() {
    var queue = ConversationQueue()
    XCTAssertFalse(queue.enqueue(id: "", group: "rent"))
    XCTAssertFalse(queue.enqueue(id: "one", group: ""))
    XCTAssertTrue(queue.enqueue(id: "one", group: "rent"))
    XCTAssertFalse(queue.enqueue(id: "one", group: "utilities"))
    XCTAssertEqual(queue.nextReady()?.group, "rent")
  }

  func testQueueRoundTripsThroughStorage() throws {
    var queue = ConversationQueue()
    XCTAssertTrue(queue.enqueue(id: "urgent", group: "rent", priority: .urgent))
    XCTAssertTrue(queue.enqueue(id: "later", group: "utilities", priority: .progress))
    XCTAssertTrue(queue.beginWork(group: "rent"))

    let data = try JSONEncoder().encode(queue)
    let restored = try JSONDecoder().decode(ConversationQueue.self, from: data)

    XCTAssertEqual(restored.queuedItems, queue.queuedItems)
    XCTAssertEqual(restored.nextReady(), queue.nextReady())
  }
}
