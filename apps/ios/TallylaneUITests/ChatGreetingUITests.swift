import Foundation
import XCTest

@MainActor
final class ChatGreetingUITests: XCTestCase {
  func testDailyGreetingDoesNotRepeatAfterRelaunch() {
    continueAfterFailure = false
    let suite = "dev.xirothedev.tallylane.test.greeting.\(UUID().uuidString)"
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-greeting-suite", suite,
    ]
    app.launch()
    app.buttons["chat.open"].tap()
    let greeting = app.staticTexts["chat.greeting.message"]
    XCTAssertTrue(greeting.waitForExistence(timeout: 10))
    XCTAssertEqual(greeting.label, "Chào bạn! Hôm nay bạn muốn xem gì?")
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    XCTAssertEqual(app.staticTexts.matching(identifier: "chat.greeting.message").count, 1)
    app.terminate()
    app.launch()
    app.buttons["chat.open"].tap()
    XCTAssertTrue(app.buttons["chat.samplePrompt"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["chat.greeting.message"].exists)
  }

  func testUnfinishedOfferStartsFreshQuestionWithoutSubmitting() {
    continueAfterFailure = false
    let suite = "dev.xirothedev.tallylane.test.greeting.\(UUID().uuidString)"
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-greeting-suite", suite, "-prototype-unfinished-demo",
    ]
    app.launch()
    app.buttons["chat.open"].tap()
    let resume = app.buttons["chat.greeting.continue"]
    XCTAssertTrue(resume.waitForExistence(timeout: 10))
    resume.tap()
    let weekly = app.buttons["chat.questions.option.weekly"]
    XCTAssertTrue(weekly.waitForExistence(timeout: 5))
    XCTAssertFalse(weekly.isSelected)
    XCTAssertFalse(app.buttons["chat.questions.send"].isEnabled)
    weekly.tap()
    XCTAssertTrue(app.buttons["chat.questions.send"].isEnabled)
    app.buttons["chat.questions.send"].tap()
    XCTAssertTrue(app.staticTexts["Hằng tuần"].waitForExistence(timeout: 5))
  }
}
