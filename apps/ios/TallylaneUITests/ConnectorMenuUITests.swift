import XCTest

@MainActor final class ConnectorMenuUITests: XCTestCase {
  func testPlusMenuOpensUnavailableConnectorsSkillsAndFile() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", "empty", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    app.openMainAgent()
    XCTAssertTrue(app.buttons["chat.attachment.add"].waitForExistence(timeout: 8))
    app.buttons["chat.attachment.add"].tap()
    XCTAssertTrue(app.buttons["chat.plus.file"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["chat.plus.connectors"].exists)
    XCTAssertTrue(app.buttons["chat.plus.skills"].exists)
    app.buttons["chat.plus.connectors"].tap()
    XCTAssertTrue(app.staticTexts["connector.status"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["connector.row.context7"].exists)
    XCTAssertTrue(app.buttons["connector.row.context7"].label.contains("Context7"))
    XCTAssertTrue(app.buttons["connector.row.context7"].label.contains("Unavailable"))
    XCTAssertFalse(app.buttons["connector.row.context7"].isEnabled)
    app.buttons["Close"].firstMatch.tap()
    app.buttons["chat.attachment.add"].tap()
    app.buttons["chat.plus.skills"].tap()
    XCTAssertTrue(app.staticTexts["skill.list.empty"].waitForExistence(timeout: 5))
  }
}
