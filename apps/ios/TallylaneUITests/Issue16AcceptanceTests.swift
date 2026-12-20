import UIKit
import XCTest

@MainActor
final class Issue16AcceptanceTests: XCTestCase {

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  func capture(_ app: XCUIApplication, name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func assertCompactTitle(_ title: String, in app: XCUIApplication) {
    let bar = app.navigationBars[title]
    XCTAssertTrue(bar.waitForExistence(timeout: 10))
    let text = bar.staticTexts[title]
    XCTAssertTrue(text.waitForExistence(timeout: 5))
    XCTAssertGreaterThanOrEqual(text.frame.minY, bar.frame.minY)
    XCTAssertLessThan(
      text.frame.minY - bar.frame.minY, 45,
      "Root title should be in the compact toolbar area rather than below a blank toolbar row"
    )
  }

  func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    return app
  }

  func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  func openInbox(_ id: String, in app: XCUIApplication) {
    let row = element("inbox.row.\(id)", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    XCTAssertTrue(element("inbox.detail.\(id)", in: app).waitForExistence(timeout: 5))
  }

  func openContext(in app: XCUIApplication) {
    let button = app.buttons["chat.context.inbox"]
    for _ in 0..<5 where !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
    XCTAssertTrue(button.isHittable)
    button.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
  }

  func send(_ text: String, in app: XCUIApplication) {
    typeDraft(text, in: app)
    app.sendAgentDraft()
    XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5))
  }

  func typeDraft(_ text: String, in app: XCUIApplication) {
    let composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    composer.tap()
    composer.typeText(text)
    XCTAssertEqual(composer.value as? String, text)
  }

  func reveal(_ element: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<6 where !element.exists || !element.isHittable {
      app.swipeUp()
    }
    XCTAssertTrue(element.exists)
  }

  func back(in app: XCUIApplication) {
    let backButton = app.navigationBars.buttons.firstMatch
    XCTAssertTrue(backButton.waitForExistence(timeout: 5))
    backButton.tap()
    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))
  }
}
