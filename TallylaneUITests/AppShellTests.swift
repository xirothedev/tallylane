import XCTest

@MainActor
final class AppShellTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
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
    let composer = app.textFields["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText("unsent draft 42")
    XCTAssertEqual(composer.value as? String, "unsent draft 42")
    app.buttons["chat.close"].tap()
    app.buttons["chat.open"].tap()
    XCTAssertEqual(app.textFields["chat.composer"].value as? String, "unsent draft 42")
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
