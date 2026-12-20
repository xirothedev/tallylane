import XCTest

@MainActor final class PersonalWorkUITests: XCTestCase {

  func capture(_ name: String) {
    let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    screenshot.name = name
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  func tap(_ element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 8), element.identifier)
    element.tap()
  }

  func goBack(in app: XCUIApplication) {
    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.004, dy: 0.45))
    let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.45))
    start.press(forDuration: 0.06, thenDragTo: end)
  }

  func dragSheet(in app: XCUIApplication) {
    let bar = app.navigationBars.containing(.button, identifier: "composer.cancel").firstMatch
    XCTAssertTrue(bar.exists)
    let grip = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0))
      .withOffset(CGVector(dx: 0, dy: -7))
    let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.76))
    grip.press(forDuration: 0.04, thenDragTo: lower, withVelocity: .fast, thenHoldForDuration: 0)
  }

  func launchApp(scenario: String = "empty") -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", scenario, "-personal-work-test-store", UUID().uuidString,
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    return app
  }

  func createTask(in app: XCUIApplication) throws {
    openTaskComposer(in: app)
    let title = app.textFields["task.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Review paid invoices")
    app.buttons["task.editor.save"].tap()
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  func openTaskComposer(in app: XCUIApplication) {
    let add = app.buttons["dock.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 8))
    add.tap()
    app.buttons["dock.task.create"].tap()
  }

  func openTask(in app: XCUIApplication) throws {
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.tasks.'"))
      .containing(.staticText, identifier: "Review paid invoices").firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 8))
    row.tap()
  }
}
