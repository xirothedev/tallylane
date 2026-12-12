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
    app.buttons["chat.open"].tap()
    let prompt = app.buttons["chat.samplePrompt"]
    XCTAssertTrue(prompt.waitForExistence(timeout: 10))
    prompt.tap()
    let demo = app.buttons["chat.questions.demo"].firstMatch
    XCTAssertTrue(demo.waitForExistence(timeout: 5))
    demo.tap()
    let weekly = app.buttons["chat.questions.option.weekly"]
    XCTAssertTrue(weekly.waitForExistence(timeout: 5))
    weekly.tap()
    app.buttons["chat.questions.next"].tap()
    app.buttons["chat.questions.option.sources"].tap()
    app.buttons["chat.questions.send"].tap()
    XCTAssertFalse(weekly.exists)
    XCTAssertTrue(app.staticTexts["Hằng tuần"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Nguồn"].exists)
  }

  func testMentionGroupAndItemRemainAccessible() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.buttons["chat.open"].tap()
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
