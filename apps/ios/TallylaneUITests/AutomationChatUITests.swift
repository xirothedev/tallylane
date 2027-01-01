import XCTest

@MainActor
final class AutomationChatUITests: XCTestCase {
  func testManualAutomationDraftRemainsAvailableWithoutAModel() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-automation-model-unavailable",
    ]
    app.launch()
    let dockAdd = app.buttons["dock.add"]
    XCTAssertTrue(dockAdd.waitForExistence(timeout: 10))
    dockAdd.tap()
    app.buttons["dock.automation.create"].tap()
    let title = app.textFields["automation.manual.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Xem chi tieu")
    let instructions = app.descendants(matching: .any)
      .matching(identifier: "automation.manual.instructions").firstMatch
    instructions.tap()
    instructions.typeText("Xem tien di cho thu Sau")
    let evidence = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    evidence.name = "automation-manual-vi"
    evidence.lifetime = .keepAlways
    add(evidence)
    app.buttons["automation.manual.save"].tap()
    XCTAssertTrue(app.otherElements["chat.composer.draftReview"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Xem chi tieu"].firstMatch.exists)
  }

  func testAutomationChatReopensWithoutAddingToMainChat() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.openWork()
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
    app.closeAgent()
    if !open.isHittable { app.swipeUp() }
    open.tap()
    XCTAssertTrue(reply.waitForExistence(timeout: 5))
    app.closeAgent()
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
    app.openWork()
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
    app.openWork()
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
    let sources = app.buttons["chat.questions.option.sources"]
    XCTAssertTrue(sources.waitForExistence(timeout: 5))
    sources.tap()
    let sendQuestions = app.buttons["chat.questions.send"]
    XCTAssertTrue(sendQuestions.waitForExistence(timeout: 5))
    sendQuestions.tap()
    XCTAssertTrue(app.staticTexts["Hằng tuần"].waitForExistence(timeout: 5))
    app.closeAgent()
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
    app.openWork()
    let row = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let open = app.buttons["chat.automation.open"]
    XCTAssertTrue(open.waitForExistence(timeout: 5))
    if !open.isHittable { app.swipeUp() }
    open.tap()
    XCTAssertTrue(app.buttons["chat.automation.samplePrompt"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["chat.urgent.notice"].exists)
    app.closeAgent()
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
    app.openWork()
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
    // iPhone pushes the Automation chat, so iOS 27 exposes BackButton at app level.
    // Wide iPad keeps the Work list beside the detail column and has no BackButton.
    let back = app.buttons["BackButton"].firstMatch
    if back.waitForExistence(timeout: 2) {
      back.tap()
    } else {
      XCTAssertTrue(app.staticTexts["Chọn một mục để xem"].waitForExistence(timeout: 5))
    }
    XCTAssertFalse(app.buttons["work.row.automations.rent-draft"].exists)
    XCTAssertTrue(app.revealMainAgent().waitForExistence(timeout: 5))
  }
}
