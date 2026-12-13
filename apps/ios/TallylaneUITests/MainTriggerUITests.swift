import XCTest

@MainActor
final class MainTriggerUITests: XCTestCase {
  func testUrgentNoticeOpensInboxWithoutRemovingQueuedItemOrDraft() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-urgent-demo",
    ]
    app.launch()
    let notice = app.buttons["chat.urgent.notice"]
    XCTAssertTrue(notice.waitForExistence(timeout: 10))
    let noticeFrame = notice.frame
    let open = app.revealMainAgent()
    XCTAssertTrue(open.isHittable)
    XCTAssertFalse(open.frame.intersects(noticeFrame), "Urgent notice must leave Chat reachable")
    open.tap()
    let composer = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft")
    XCTAssertTrue(notice.waitForExistence(timeout: 5))
    notice.tap()
    let detail = app.descendants(matching: .any).matching(identifier: "inbox.detail.rent-proposal")
      .firstMatch
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let openChat = app.buttons["chat.context.inbox"]
    XCTAssertTrue(openChat.waitForExistence(timeout: 5))
    openChat.tap()
    let queueItem = app.buttons["chat.queue.item.sample-rent-alert"]
    XCTAssertTrue(queueItem.waitForExistence(timeout: 5))
    let reopened = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
    XCTAssertEqual(reopened.value as? String, "unsent draft")
    XCTAssertFalse(app.buttons["chat.urgent.notice"].exists)
  }
}
