import XCTest

@MainActor
final class SyntheticCodeChatUITests: XCTestCase {
  func testDebugSampleShowsASeparateValidatedComponent() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-debug-menu",
    ]
    app.launch()
    app.buttons["chat.open"].tap()
    let run = app.buttons["chat.codeSample.run"]
    XCTAssertTrue(run.waitForExistence(timeout: 10))
    run.tap()
    let total = app.staticTexts["chat.codeSample.total"]
    XCTAssertTrue(total.waitForExistence(timeout: 10))
    XCTAssertEqual(total.label, "200")
    XCTAssertTrue(app.staticTexts["chat.codeSample.label"].exists)
  }
}
