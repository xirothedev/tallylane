import UIKit
import XCTest

@MainActor
final class PrototypeFlowTests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = false }

  func testUnifiedWorkListAndDetails() {
    let app = launch(appearance: "dark")
    app.openWork()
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
    app.dismissTopSheet()
    let approve = app.buttons["draft.approve.rent-draft"]
    reveal(approve, scrolling: detail)
    approve.tap()
    app.buttons["approval.confirm"].firstMatch.tap()
    let status = element("draft.status.rent-draft", in: app)
    XCTAssertTrue(status.waitForExistence(timeout: 5))
    XCTAssertTrue(status.label.contains("Đã duyệt"))
    XCTAssertFalse(element("prototype.feedback", in: app).exists)
    XCTAssertTrue(app.buttons["draft.run.rent-draft"].exists)
    capture("mock-approval-light", app: app)
  }

  func testChatCreatesSampleDraftWithoutSeparateHistory() {
    let app = launch(appearance: "dark")
    app.openWork()
    app.openMainAgent()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("chat.prototype.notice", in: app).exists)
    app.buttons["chat.samplePrompt"].tap()
    XCTAssertTrue(element("chat.draft", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("chat.prototype.response", in: app).exists)
    let panel = element("chat.composer.draftReview", in: app)
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(panel.waitForExistence(timeout: 5))
    assertDraftReviewChoices(in: panel)
    XCTAssertFalse(composer.exists)
    capture("chat-draft-dark", app: app)
    app.buttons["draft.review.close"].tap()
    XCTAssertFalse(panel.exists)
    let reopen = app.buttons["draft.review.open.chat-draft"]
    reveal(reopen, scrolling: element("chat.content", in: app), above: composer.frame.minY)
    reopen.tap()
    XCTAssertTrue(panel.waitForExistence(timeout: 5))
    panel.buttons["draft.edit.chat-draft"].tap()
    let titleField = panel.buttons["draft.editor.field.title"]
    XCTAssertTrue(titleField.waitForExistence(timeout: 5))
    XCTAssertFalse(composer.exists)
    XCTAssertFalse(panel.descendants(matching: .any)["draft.revise.prompt"].exists)
    titleField.tap()
    let prompt = panel.staticTexts["draft.editor.prompt.title"]
    XCTAssertTrue(prompt.waitForExistence(timeout: 5))
    XCTAssertGreaterThanOrEqual(prompt.frame.minY, titleField.frame.maxY)
    let title = panel.textFields["draft.editor.title"]
    XCTAssertTrue(title.exists)
    capture("chat-draft-inline-field", app: app)
    title.tap()
    title.typeText(" QA")
    panel.buttons["draft.editor.save"].tap()
    XCTAssertTrue(panel.buttons["draft.approve.chat-draft"].waitForExistence(timeout: 5))
    assertDraftReviewChoices(in: panel)
    XCTAssertFalse(composer.exists)
    XCTAssertFalse(panel.buttons["draft.editor.save"].exists)
    capture("chat-draft-review-after-save", app: app)
    XCTAssertFalse(app.buttons["chat.history"].exists)
    XCTAssertFalse(app.buttons["chat.new"].exists)
    app.closeAgent()
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 5))
  }

  private func assertDraftReviewChoices(
    in panel: XCUIElement, file: StaticString = #filePath, line: UInt = #line
  ) {
    let approve = panel.buttons["draft.approve.chat-draft"]
    let edit = panel.buttons["draft.edit.chat-draft"]
    let revision = panel.descendants(matching: .any)["draft.revise.prompt"]
    XCTAssertTrue(approve.exists && edit.exists && revision.exists, file: file, line: line)
    XCTAssertEqual(revision.label, "Nhập chỉnh sửa", file: file, line: line)
    XCTAssertLessThan(approve.frame.midY, edit.frame.midY, file: file, line: line)
    XCTAssertLessThan(edit.frame.midY, revision.frame.midY, file: file, line: line)
    XCTAssertTrue(panel.buttons["draft.revise.send"].exists, file: file, line: line)
    XCTAssertFalse(panel.buttons["draft.revise.chat-draft"].exists, file: file, line: line)
  }

  func testEmptyAndSimulatedFailureRecoverThroughOrdinaryControls() {
    let app = launch(appearance: "light", scenario: "empty")
    app.openWork()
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
    XCTAssertFalse(element("prototype.feedback", in: app).exists)
    capture("accepted-task-light", app: app)
  }

  func testMockRunAndEditingRequireRenewedApproval() {
    let app = launch(appearance: "dark")
    app.openWork()
    element("work.row.automations.weekly-check", in: app).tap()
    let detail = element("work.detail.weekly-check", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let run = app.buttons["draft.run.weekly-check"]
    let dock = app.buttons["navigation.work"]
    reveal(run, scrolling: detail, above: dock.exists ? dock.frame.minY : .infinity)
    run.tap()
    let runFeedback = element("draft.actionFeedback.weekly-check", in: app)
    XCTAssertTrue(runFeedback.waitForExistence(timeout: 5))
    XCTAssertTrue(runFeedback.label.contains("Kết quả gần đây"), runFeedback.label)
    let result = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'automation.result.'")
    ).firstMatch
    XCTAssertTrue(result.exists, "The run should be listed under the automation it belongs to")
    XCTAssertFalse(element("prototype.feedback", in: app).exists)
    let edit = app.buttons["draft.edit.weekly-check"]
    reveal(edit, scrolling: detail, above: dock.exists ? dock.frame.minY : .infinity)
    edit.tap()
    let title = app.textFields["draft.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText(" (mẫu)")
    app.buttons["draft.editor.save"].tap()
    XCTAssertTrue(app.buttons["draft.approve.weekly-check"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["draft.run.weekly-check"].exists)
    XCTAssertFalse(runFeedback.exists)
    XCTAssertFalse(element("prototype.feedback", in: app).exists)
    capture("edited-draft-awaiting-approval-dark", app: app)
  }
  func testWideIPadContextChatAndMainChat() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else {
      throw XCTSkip("Three-column iPad layout is tested on the iPad destination.")
    }
    let app = launch(appearance: "dark", orientation: .landscapeLeft)
    app.openWork()
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(element("work.detail.rent-draft", in: app).exists)
    capture("ipad-wide-work-dark", app: app)
    let context = app.buttons["chat.context.work"]
    reveal(context, scrolling: element("work.detail.rent-draft", in: app))
    context.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("work.detail.rent-draft", in: app).exists)
    capture("ipad-context-chat-dark", app: app)
    app.closeAgent()
    app.openMainAgent()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(element("navigation.work", in: app).exists)
    capture("ipad-main-chat-dark", app: app)
    app.closeAgent()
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

  private func reveal(
    _ target: XCUIElement, scrolling container: XCUIElement, above bottomEdge: CGFloat = .infinity
  ) {
    for _ in 0..<6 {
      if target.exists && target.isHittable && target.frame.maxY <= bottomEdge { return }
      container.swipeUp()
    }
    XCTAssertTrue(target.isHittable, "Expected control to be reachable by scrolling")
    XCTAssertLessThanOrEqual(target.frame.maxY, bottomEdge)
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
