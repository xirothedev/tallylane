import XCTest

@MainActor final class ArtifactPageUITests: XCTestCase {
  func testArtifactPageShowsTabsShareAndHonestLocalStates() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", "empty", "-personal-work-test-store", UUID().uuidString,
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    XCTAssertTrue(app.buttons["navigation.more"].waitForExistence(timeout: 8))
    app.buttons["navigation.more"].tap()
    app.buttons["menu.documents"].tap()
    app.buttons["document.library.add"].tap()
    app.buttons["document.library.create"].tap()
    let personal = app.buttons["document.location.personal"]
    XCTAssertTrue(personal.waitForExistence(timeout: 8))
    personal.tap()
    let title = app.textFields["document.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 8))
    title.tap()
    title.typeText("December notes")
    let summary = app.textFields["artifact.editor.summary"]
    XCTAssertTrue(summary.waitForExistence(timeout: 5))
    summary.tap()
    summary.typeText("Short summary")
    app.buttons["document.editor.save"].tap()
    assertArtifactChrome(app)
    addTab(app)
    assertShareAndBrowserStayLocal(app)
    requestChangeWithoutEditing(app)
  }

  private func assertArtifactChrome(_ app: XCUIApplication) {
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 8))
    XCTAssertTrue(app.buttons["artifact.tab.menu"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Short summary"].exists)
  }

  private func addTab(_ app: XCUIApplication) {
    app.buttons["artifact.tab.menu"].tap()
    XCTAssertTrue(app.buttons["artifact.tab.new"].waitForExistence(timeout: 5))
    app.buttons["artifact.tab.new"].tap()
    let tabName = app.textFields["Tab name"]
    if tabName.waitForExistence(timeout: 3) {
      tabName.tap()
      tabName.typeText("Sources")
      app.buttons["Create"].tap()
    }
    XCTAssertTrue(app.buttons["artifact.tab.menu"].waitForExistence(timeout: 5))
  }

  private func assertShareAndBrowserStayLocal(_ app: XCUIApplication) {
    app.buttons["artifact.detail.share"].tap()
    XCTAssertTrue(app.buttons["artifact.share.privateLink"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["artifact.share.privateLink"].isEnabled)
    XCTAssertTrue(app.staticTexts["Private links are unavailable. No data is sent."].exists)
    app.buttons["Close"].firstMatch.tap()
    app.buttons["document.detail.actions"].tap()
    app.buttons["artifact.menu.browser"].tap()
    XCTAssertTrue(
      app.alerts["This Artifact opens only in Tallylane. There is no browser page."]
        .waitForExistence(timeout: 5))
    app.alerts.buttons.firstMatch.tap()
  }

  private func requestChangeWithoutEditing(_ app: XCUIApplication) {
    let request = app.textFields["artifact.change.request"]
    XCTAssertTrue(request.waitForExistence(timeout: 5))
    request.tap()
    request.typeText("Add a heading")
    app.buttons["artifact.change.send"].tap()
    XCTAssertTrue(app.buttons["Open Editor"].waitForExistence(timeout: 5))
    app.buttons["Open Editor"].tap()
    XCTAssertTrue(app.textFields["document.editor.title"].waitForExistence(timeout: 5))
    app.buttons["composer.cancel"].tap()
    XCTAssertTrue(app.staticTexts["December notes"].waitForExistence(timeout: 5))
  }
}
