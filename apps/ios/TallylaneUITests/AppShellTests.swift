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
    checkNavigation(language: "vi", workTitle: "Công việc")
  }

  func testEnglishNavigationAndChatDismissal() {
    checkNavigation(language: "en", workTitle: "Work")
  }

  func testGeneralChatDraftSurvivesDismissal() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.openMainAgent()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft 42")
    XCTAssertEqual(composer.value as? String, "unsent draft 42")
    app.closeAgent()
    app.openMainAgent()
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
    app.openMainAgent()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft 42")
    XCTAssertEqual(composer.value as? String, "unsent draft 42")
    app.closeAgent()
    app.openMainAgent()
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
    app.openMainAgent()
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
    app.closeAgent()
    app.openMainAgent()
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
    app.openMainAgent()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    let text = "rapid draft 12345"
    composer.typeText(text)
    XCTAssertEqual(composer.value as? String, text)
    app.closeAgent()
    app.openMainAgent()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    XCTAssertEqual(reopened.value as? String, text)
  }

  func testNoNewConversationActionPreservesDraft() {
    let app = XCUIApplication()
    app.launch()
    app.openMainAgent()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("draft before new conversation")
    XCTAssertEqual(composer.value as? String, "draft before new conversation")
    XCTAssertFalse(app.buttons["chat.history"].exists)
    XCTAssertFalse(app.buttons["chat.new"].exists)
    app.closeAgent()
    app.openMainAgent()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    XCTAssertEqual(reopened.value as? String, "draft before new conversation")
  }

  func testSendDismissesKeyboardAndClearsDraft() {
    let app = XCUIApplication()
    app.launch()
    app.openMainAgent()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("send focus test")
    XCTAssertEqual(composer.value as? String, "send focus test")
    let hadKeyboard = app.keyboards.firstMatch.exists
    app.sendAgentDraft()
    let sent = app.staticTexts["send focus test"].firstMatch
    XCTAssertTrue(sent.waitForExistence(timeout: 10))
    dismissDraftReviewIfPresent(app)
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
    app.closeAgent()
    app.openMainAgent()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    let reopenedValue = (reopened.value as? String) ?? ""
    XCTAssertTrue(
      reopenedValue.isEmpty, "Draft should not resurrect after send+reopen, got: \(reopenedValue)")
  }

  func testSendClearsDraftAndDoesNotResurrectOnReopen() {
    let app = XCUIApplication()
    app.launch()
    app.openMainAgent()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("draft to send")
    XCTAssertEqual(composer.value as? String, "draft to send")
    app.sendAgentDraft()
    // Composer should be cleared after send.
    dismissDraftReviewIfPresent(app)
    let cleared = element("chat.composer", in: app)
    XCTAssertTrue(cleared.waitForExistence(timeout: 10))
    // Give UI a moment to settle by waiting for the sent message to appear.
    let sent = app.staticTexts["draft to send"].firstMatch
    XCTAssertTrue(sent.waitForExistence(timeout: 10))
    XCTAssertNotEqual(cleared.value as? String, "draft to send")
    let valueAfterSend = (cleared.value as? String) ?? ""
    XCTAssertTrue(
      valueAfterSend.isEmpty, "Composer should be empty after send, got: \(valueAfterSend)")
    app.closeAgent()
    app.openMainAgent()
    let reopened = element("chat.composer", in: app)
    XCTAssertTrue(reopened.waitForExistence(timeout: 10))
    let reopenedValue = (reopened.value as? String) ?? ""
    XCTAssertTrue(
      reopenedValue.isEmpty, "Draft should not resurrect after send+reopen, got: \(reopenedValue)")
  }

  private func checkNavigation(language: String, workTitle: String) {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language]
    app.launch()

    XCTAssertTrue(element("overview.content", in: app).waitForExistence(timeout: 10))
    app.openWork()
    XCTAssertTrue(app.navigationBars[workTitle].waitForExistence(timeout: 10))
    XCTAssertTrue(element("work.content", in: app).exists)

    element("navigation.inbox", in: app).tap()
    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))

    app.openMainAgent()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(app.navigationBars["Agent"].exists)
    app.closeAgent()

    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))
    element("navigation.work", in: app).tap()
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 5))
  }

  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  /// A sent message can open the draft review in place of the composer; close it so the composer
  /// state can be asserted.
  private func dismissDraftReviewIfPresent(_ app: XCUIApplication) {
    let review = element("chat.composer.draftReview", in: app)
    guard review.waitForExistence(timeout: 5) else { return }
    let close = app.buttons["draft.review.close"]
    if close.waitForExistence(timeout: 5) {
      close.tap()
    }
  }
}
