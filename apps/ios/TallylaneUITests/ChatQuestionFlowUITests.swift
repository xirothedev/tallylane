import XCTest

@MainActor
final class ChatQuestionFlowUITests: XCTestCase {
  func testSampleQuestionsShowSubmittedSummary() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", "dark", "-prototype-scenario", "samples",
    ]
    app.launch()
    app.openMainAgent()
    let prompt = app.buttons["chat.samplePrompt"]
    XCTAssertTrue(prompt.waitForExistence(timeout: 10))
    prompt.tap()
    let closeReview = app.buttons["draft.review.close"]
    XCTAssertTrue(closeReview.waitForExistence(timeout: 5))
    closeReview.tap()
    let demo = app.buttons["chat.questions.demo"].firstMatch
    XCTAssertTrue(demo.waitForExistence(timeout: 5))
    demo.tap()
    let panel = app.descendants(matching: .any).matching(identifier: "chat.composer.questions")
      .firstMatch
    let composer = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
    XCTAssertTrue(panel.waitForExistence(timeout: 5))
    let answer = panel.descendants(matching: .any).matching(identifier: "chat.questions.custom")
      .firstMatch
    XCTAssertTrue(answer.exists)
    XCTAssertEqual(answer.label, "Nhập câu trả lời khác…")
    XCTAssertFalse(composer.exists)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "ask-question-liquid-glass"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    let weekly = app.buttons["chat.questions.option.weekly"]
    XCTAssertTrue(weekly.waitForExistence(timeout: 5))
    weekly.tap()
    app.buttons["chat.questions.next"].tap()
    app.buttons["chat.questions.option.sources"].tap()
    app.buttons["chat.questions.send"].tap()
    XCTAssertTrue(app.staticTexts["Hằng tuần"].waitForExistence(timeout: 5))
    XCTAssertFalse(panel.exists)
    XCTAssertTrue(composer.exists)
    XCTAssertTrue(app.staticTexts["Nguồn"].exists)
  }

  func testMentionGroupAndItemRemainAccessible() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.openMainAgent()
    let composer = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("@")
    let work = app.buttons["chat.mention.group.work"]
    XCTAssertTrue(work.waitForExistence(timeout: 5))
    work.tap()
    let item = app.buttons["chat.mention.work.rent-draft"]
    XCTAssertTrue(item.waitForExistence(timeout: 5))
    item.tap()
    XCTAssertFalse(work.exists)
    XCTAssertTrue(app.buttons["chat.attachment.remove"].exists)
  }
}
