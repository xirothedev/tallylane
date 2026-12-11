import XCTest

@MainActor
final class AppShellTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated {
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func testVietnameseNavigationAndChatDismissal() {
    checkNavigation(language: "vi", workTitle: "Công việc", closeTitle: "Đóng")
  }

  func testEnglishNavigationAndChatDismissal() {
    checkNavigation(language: "en", workTitle: "Work", closeTitle: "Close")
  }

  func testGeneralChatDraftSurvivesDismissal() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft 42")
    XCTAssertEqual(composer.value as? String, "unsent draft 42")
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    XCTAssertEqual(reopened.value as? String, "unsent draft 42")
  }

  func testGeneralChatDraftSurvivesDismissal_WithTimeline() {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-debug-draft-timeline",
    ]
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft 42")
    XCTAssertEqual(composer.value as? String, "unsent draft 42")
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    let observed = reopened.value as? String
    let timeline = app.descendants(matching: .any).matching(identifier: "debug.draftTimeline")
      .firstMatch
    let timelineLabel = timeline.exists ? (timeline.label) : "<missing>"
    let attachment = XCTAttachment(string: "observed=\(observed ?? "<nil>")\n\(timelineLabel)")
    attachment.name = "draft-timeline"
    attachment.lifetime = .keepAlways
    add(attachment)
    XCTAssertEqual(observed, "unsent draft 42")
  }

  func testGeneralChatDraftSurvivesDismissal_WithTimeline_MultilineComposer() {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-debug-draft-timeline",
    ]
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft 42")
    let preDismiss = composer.value as? String

    // Capture evidence even if pre-dismiss assertion will fail.
    let preScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    preScreenshot.name = "multiline-composer-pre-dismiss"
    preScreenshot.lifetime = .keepAlways
    add(preScreenshot)
    let preTimeline = app.descendants(matching: .any).matching(identifier: "debug.draftTimeline")
      .firstMatch
    let preTimelineLabel = preTimeline.exists ? preTimeline.label : "<missing-timeline>"
    let preAttachment = XCTAttachment(
      string: "preDismiss=\(preDismiss ?? "<nil>")\n\(preTimelineLabel)")
    preAttachment.name = "draft-timeline-multiline-pre-dismiss"
    preAttachment.lifetime = .keepAlways
    add(preAttachment)

    XCTAssertEqual(preDismiss, "unsent draft 42")
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    let observed = reopened.value as? String
    let timeline = app.descendants(matching: .any).matching(identifier: "debug.draftTimeline")
      .firstMatch
    let timelineLabel = timeline.exists ? (timeline.label) : "<missing>"
    let attachment = XCTAttachment(string: "observed=\(observed ?? "<nil>")\n\(timelineLabel)")
    attachment.name = "draft-timeline-multiline"
    attachment.lifetime = .keepAlways
    add(attachment)
    XCTAssertEqual(observed, "unsent draft 42")
  }

  func testRapidTypingRetainsExactDraft() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    let text = "rapid draft 12345"
    composer.typeText(text)
    XCTAssertEqual(composer.value as? String, text)
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    XCTAssertEqual(reopened.value as? String, text)
  }

  func testNoNewConversationActionPreservesDraft() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("draft before new conversation")
    XCTAssertEqual(composer.value as? String, "draft before new conversation")
    XCTAssertFalse(app.buttons["chat.history"].exists)
    XCTAssertFalse(app.buttons["chat.new"].exists)
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    XCTAssertEqual(reopened.value as? String, "draft before new conversation")
  }

  func testSendDismissesKeyboardAndClearsDraft() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("send focus test")
    XCTAssertEqual(composer.value as? String, "send focus test")
    let hadKeyboard = app.keyboards.count > 0
    app.buttons["chat.send"].tap()
    let sent = app.staticTexts["send focus test"].firstMatch
    XCTAssertTrue(sent.waitForExistence(timeout: 10))
    let cleared = element("chat.composer", in: app)
    XCTAssertTrue(cleared.waitForExistence(timeout: 10))
    let valueAfterSend = (cleared.value as? String) ?? ""
    XCTAssertTrue(
      valueAfterSend.isEmpty, "Composer should be empty after send, got: \(valueAfterSend)")
    // Send should dismiss keyboard/focus (programmatic unfocus).
    if hadKeyboard {
      let keyboardGone = NSPredicate(format: "count == 0")
      let exp = expectation(for: keyboardGone, evaluatedWith: app.keyboards, handler: nil)
      let result = XCTWaiter.wait(for: [exp], timeout: 5)
      XCTAssertEqual(result, .completed, "Keyboard should dismiss after send")
    }
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    let reopenedValue = (reopened.value as? String) ?? ""
    XCTAssertTrue(
      reopenedValue.isEmpty, "Draft should not resurrect after send+reopen, got: \(reopenedValue)")
  }

  func testSendClearsDraftAndDoesNotResurrectOnReopen() {
    let app = XCUIApplication()
    app.launch()
    app.buttons["chat.open"].tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("draft to send")
    XCTAssertEqual(composer.value as? String, "draft to send")
    app.buttons["chat.send"].tap()
    // Composer should be cleared after send.
    let cleared = element("chat.composer", in: app)
    XCTAssertTrue(cleared.waitForExistence(timeout: 10))
    // Give UI a moment to settle by waiting for the sent message to appear.
    let sent = app.staticTexts["draft to send"].firstMatch
    XCTAssertTrue(sent.waitForExistence(timeout: 10))
    XCTAssertNotEqual(cleared.value as? String, "draft to send")
    let valueAfterSend = (cleared.value as? String) ?? ""
    XCTAssertTrue(
      valueAfterSend.isEmpty, "Composer should be empty after send, got: \(valueAfterSend)")
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    let reopenedValue = (reopened.value as? String) ?? ""
    XCTAssertTrue(
      reopenedValue.isEmpty, "Draft should not resurrect after send+reopen, got: \(reopenedValue)")
  }

  private func checkNavigation(language: String, workTitle: String, closeTitle: String) {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language]
    app.launch()

    XCTAssertTrue(app.navigationBars[workTitle].waitForExistence(timeout: 10))
    XCTAssertTrue(element("work.content", in: app).exists)

    element("navigation.inbox", in: app).tap()
    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))

    app.buttons["chat.open"].tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertEqual(app.buttons["chat.close"].label, closeTitle)
    app.buttons["chat.close"].tap()

    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))
    element("navigation.work", in: app).tap()
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 5))
  }

  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }
}
