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

  func testDuplicateAndEmptyTriggerIdentitiesAreRejected() {
    var queue = ConversationQueue()
    XCTAssertFalse(queue.enqueue(id: "", group: "rent"))
    XCTAssertFalse(queue.enqueue(id: "one", group: ""))
    XCTAssertTrue(queue.enqueue(id: "one", group: "rent"))
    XCTAssertFalse(queue.enqueue(id: "one", group: "utilities"))
    XCTAssertEqual(queue.nextReady()?.group, "rent")
  }
}
