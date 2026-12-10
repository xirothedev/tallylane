import XCTest

@MainActor
final class ConversationSectionUITests: XCTestCase {
  func testIdleBoundaryShowsExtractiveRecap() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-section-demo",
    ]
    app.launch()
    app.buttons["chat.open"].tap()
    let recap = app.staticTexts["chat.section.recap"].firstMatch
    XCTAssertTrue(recap.waitForExistence(timeout: 10))
    XCTAssertEqual(
      app.staticTexts["chat.section.excerpt.0"].firstMatch.label, "Yêu cầu mẫu thứ nhất")
  }
}
