import UIKit
import XCTest

@MainActor
final class PrototypeFlowTests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = false }

  func testUnifiedWorkListAndDetails() {
    let app = launch(appearance: "dark")
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 10))
    XCTAssertFalse(element("work.more.automations", in: app).exists)
    XCTAssertFalse(element("work.row.suggested.review-category", in: app).exists)
    capture("work-dark", app: app)
    let fourth = element("work.row.automations.source-review", in: app)
    reveal(fourth, scrolling: element("work.content", in: app))
    fourth.tap()
    XCTAssertTrue(element("work.detail.source-review", in: app).waitForExistence(timeout: 5))
    capture("work-details-dark", app: app)
  }

  func testInboxSourcesAndMockApproval() {
    let app = launch(appearance: "light")
    element("navigation.inbox", in: app).tap()
    element("inbox.row.rent-proposal", in: app).tap()
    let detail = element("inbox.detail.rent-proposal", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let source = element("source.rent-proposal.rent-oct", in: app)
    XCTAssertFalse(source.exists)
    capture("inbox-collapsed-light", app: app)
    element("citations.rent-proposal", in: app).tap()
    XCTAssertTrue(source.waitForExistence(timeout: 5))
    source.tap()
    XCTAssertTrue(element("source.detail", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("source.amount", in: app).exists)
    capture("source-light", app: app)
    app.buttons["source.close"].tap()
    let approve = app.buttons["draft.approve.rent-draft"]
    reveal(approve, scrolling: detail)
    approve.tap()
    app.buttons["approval.confirm"].firstMatch.tap()
    XCTAssertTrue(element("prototype.feedback", in: app).waitForExistence(timeout: 5))
    XCTAssertFalse(element("prototype.feedback", in: app).label.isEmpty)
    XCTAssertTrue(app.buttons["draft.run.rent-draft"].exists)
    capture("mock-approval-light", app: app)
  }

  func testChatCreatesSampleDraftWithoutSeparateHistory() {
    let app = launch(appearance: "dark")
    app.buttons["chat.open"].tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("chat.prototype.notice", in: app).exists)
    app.buttons["chat.samplePrompt"].tap()
    XCTAssertTrue(element("chat.draft", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("chat.prototype.response", in: app).exists)
    XCTAssertTrue(app.buttons["draft.approve.chat-draft"].exists)
    capture("chat-draft-dark", app: app)
    XCTAssertFalse(app.buttons["chat.history"].exists)
    XCTAssertFalse(app.buttons["chat.new"].exists)
    app.buttons["chat.close"].tap()
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 5))
  }

  func testEmptyAndSimulatedFailureRecoverThroughOrdinaryControls() {
    let app = launch(appearance: "light", scenario: "empty")
    XCTAssertTrue(element("work.empty", in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Chưa có công việc"].exists)
    capture("empty-light", app: app)
    app.buttons["prototype.menu"].tap()
    app.buttons["Trạng thái lỗi"].tap()
    XCTAssertTrue(element("prototype.error", in: app).waitForExistence(timeout: 5))
    capture("simulated-error-light", app: app)
    let retry = app.buttons["demo.retry"]
    if retry.exists { retry.tap() } else { app.buttons["Thử lại"].firstMatch.tap() }
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 5))
  }

  func testSuggestedTaskCanBeAcceptedAndCompleted() {
    let app = launch(appearance: "light")
    element("navigation.inbox", in: app).tap()
    let suggestion = element("inbox.row.review-item", in: app)
    reveal(suggestion, scrolling: element("inbox.content", in: app))
    suggestion.tap()
    let detail = element("inbox.detail.review-item", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let accept = app.buttons["task.accept.review-category"]
    reveal(accept, scrolling: detail)
    accept.tap()
    let workLink = element("inbox.work.review-item", in: app)
    reveal(workLink, scrolling: detail)
    workLink.tap()
    XCTAssertTrue(app.buttons["task.toggle.review-category"].waitForExistence(timeout: 5))
    app.buttons["task.toggle.review-category"].tap()
    XCTAssertTrue(app.staticTexts["Đã xong"].exists)
    capture("accepted-task-light", app: app)
  }

  func testMockRunAndEditingRequireRenewedApproval() {
    let app = launch(appearance: "dark")
    element("work.row.automations.weekly-check", in: app).tap()
    let detail = element("work.detail.weekly-check", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let run = app.buttons["draft.run.weekly-check"]
    reveal(run, scrolling: detail)
    run.tap()
    XCTAssertTrue(element("prototype.feedback", in: app).label.contains("Hộp thư"))
    app.buttons["draft.edit.weekly-check"].tap()
    let title = app.textFields["draft.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText(" (mẫu)")
    app.buttons["draft.editor.save"].tap()
    XCTAssertTrue(app.buttons["draft.approve.weekly-check"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["draft.run.weekly-check"].exists)
    capture("edited-draft-awaiting-approval-dark", app: app)
  }
  func testWideIPadContextChatAndMainChat() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else {
      throw XCTSkip("Three-column iPad layout is tested on the iPad destination.")
    }
    let app = launch(appearance: "dark", orientation: .landscapeLeft)
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(element("work.detail.rent-draft", in: app).exists)
    capture("ipad-wide-work-dark", app: app)
    let context = app.buttons["chat.context.work"]
    reveal(context, scrolling: element("work.detail.rent-draft", in: app))
    context.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("work.detail.rent-draft", in: app).exists)
    capture("ipad-context-chat-dark", app: app)
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("navigation.work", in: app).exists)
    capture("ipad-main-chat-dark", app: app)
    app.buttons["chat.close"].tap()
    XCTAssertTrue(element("work.detail.rent-draft", in: app).waitForExistence(timeout: 5))
  }

  private func launch(
    appearance: String, scenario: String = "samples",
    orientation: UIDeviceOrientation = .portrait
  ) -> XCUIApplication {
    XCUIDevice.shared.orientation = orientation
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", appearance, "-prototype-scenario", scenario,
    ]
    app.launch()
    return app
  }

  private func reveal(_ target: XCUIElement, scrolling container: XCUIElement) {
    for _ in 0..<6 {
      if target.exists && target.isHittable { return }
      container.swipeUp()
    }
    XCTAssertTrue(target.isHittable, "Expected control to be reachable by scrolling")
  }

  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  private func capture(_ name: String, app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
