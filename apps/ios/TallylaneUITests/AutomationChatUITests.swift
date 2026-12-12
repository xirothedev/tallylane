import XCTest

@MainActor
final class AutomationChatUITests: XCTestCase {
  func testAutomationChatReopensWithoutAddingToMainChat() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let row = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let open = app.buttons["chat.automation.open"]
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    if !open.isHittable { app.swipeUp() }
    open.tap()
    let sample = app.buttons["chat.automation.samplePrompt"]
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()
    let reply = app.staticTexts["chat.automation.reply"]
    XCTAssertTrue(reply.waitForExistence(timeout: 5))
    app.buttons["chat.close"].tap()
    if !open.isHittable { app.swipeUp() }
    open.tap()
    XCTAssertTrue(reply.waitForExistence(timeout: 5))
    app.buttons["chat.close"].tap()
    let main = app.buttons["chat.context.work"]
    if !main.isHittable { app.swipeUp() }
    main.tap()
    XCTAssertFalse(reply.exists)
    XCTAssertTrue(app.buttons["chat.samplePrompt"].waitForExistence(timeout: 5))
  }

  func testAutomationMentionRequiresExplicitReplacement() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let row = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let open = app.buttons["chat.automation.open"]
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    if !open.isHittable { app.swipeUp() }
    open.tap()
    XCTAssertTrue(app.buttons["chat.attachment.remove"].waitForExistence(timeout: 5))
    let composer = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
    composer.tap()
    composer.typeText("@")
    let inbox = app.buttons["chat.mention.group.inbox"]
    XCTAssertTrue(inbox.waitForExistence(timeout: 5))
    inbox.tap()
    let item = app.buttons["chat.mention.inbox.rent-proposal"]
    XCTAssertTrue(item.waitForExistence(timeout: 5))
    item.tap()
    let keep = app.buttons["chat.attachment.keep"]
    XCTAssertTrue(keep.waitForExistence(timeout: 5))
    keep.tap()
    XCTAssertFalse(keep.exists)
    XCTAssertTrue(app.buttons["chat.attachment.remove"].exists)
  }

  func testAutomationQuestionsStayInAutomationConversation() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let row = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let open = app.buttons["chat.automation.open"]
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    if !open.isHittable { app.swipeUp() }
    open.tap()
    let sample = app.buttons["chat.automation.samplePrompt"]
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()
    let demo = app.buttons["chat.questions.demo"].firstMatch
    XCTAssertTrue(demo.waitForExistence(timeout: 5))
    demo.tap()
    let weekly = app.buttons["chat.questions.option.weekly"]
    XCTAssertTrue(weekly.waitForExistence(timeout: 5))
    weekly.tap()
    app.buttons["chat.questions.next"].tap()
    app.buttons["chat.questions.option.sources"].tap()
    app.buttons["chat.questions.send"].tap()
    XCTAssertTrue(app.staticTexts["Hằng tuần"].waitForExistence(timeout: 5))
    app.buttons["chat.close"].tap()
    let main = app.buttons["chat.context.work"]
    if !main.isHittable { app.swipeUp() }
    main.tap()
    XCTAssertFalse(app.staticTexts["Hằng tuần"].exists)
    XCTAssertTrue(app.buttons["chat.samplePrompt"].waitForExistence(timeout: 5))
  }

  func testUrgentMainNoticeStaysOutOfAutomationChat() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-urgent-demo",
    ]
    app.launch()
    let row = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let open = app.buttons["chat.automation.open"]
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    if !open.isHittable { app.swipeUp() }
    open.tap()
    XCTAssertTrue(app.buttons["chat.automation.samplePrompt"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["chat.urgent.notice"].exists)
    app.buttons["chat.close"].tap()
    let main = app.buttons["chat.context.work"]
    if !main.isHittable { app.swipeUp() }
    main.tap()
    XCTAssertTrue(app.buttons["chat.urgent.notice"].waitForExistence(timeout: 5))
  }

  func testDeletingAutomationClosesItsChatAndKeepsMainConversation() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let row = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let open = app.buttons["chat.automation.open"]
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    if !open.isHittable { app.swipeUp() }
    open.tap()
    let menu = app.buttons["chat.automation.menu"]
    XCTAssertTrue(menu.waitForExistence(timeout: 5))
    menu.tap()
    app.buttons["Xóa tự động hóa"].tap()
    let confirm = app.buttons["Xóa"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.tap()
    XCTAssertTrue(app.buttons["chat.automation.menu"].waitForNonExistence(timeout: 10))
    XCTAssertFalse(app.buttons["chat.automation.open"].exists)
    // iOS 27 exposes the back button at app level rather than under navigationBars.
    let back = app.buttons["BackButton"].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 5))
    back.tap()
    XCTAssertFalse(app.buttons["work.row.automations.rent-draft"].exists)
    XCTAssertTrue(app.buttons["chat.open"].waitForExistence(timeout: 5))
  }
}
