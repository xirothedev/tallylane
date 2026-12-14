import XCTest

@MainActor final class PersonalWorkUITests: XCTestCase {
  func testCreatesDocumentFromTaskAndKeepsLinkAfterRelaunch() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp()
    try createTask(in: app)
    try openTask(in: app)
    let add = app.buttons["task.documents.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 8))
    add.tap()
    app.buttons["Create Document"].firstMatch.tap()
    let personal = app.buttons["document.location.personal"]
    XCTAssertTrue(personal.waitForExistence(timeout: 5))
    personal.tap()
    let title = app.textFields["document.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("December planning notes")
    app.buttons["document.editor.save"].tap()
    let link = app.buttons.containing(.staticText, identifier: "December planning notes").firstMatch
    XCTAssertTrue(link.waitForExistence(timeout: 8))
    app.terminate()
    app.launch()
    try openTask(in: app)
    XCTAssertTrue(link.waitForExistence(timeout: 8))
    link.tap()
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 5))
    let leadingEdge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.004, dy: 0.45))
    leadingEdge.press(
      forDuration: 0.06,
      thenDragTo: app.coordinate(
        withNormalizedOffset: CGVector(dx: 0.82, dy: 0.45)))
    XCTAssertTrue(add.waitForExistence(timeout: 5))

  }

  func testDirtyTaskSwipeAndCancelOfferKeepEditingAndDiscard() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp()
    openTaskComposer(in: app)
    let title = app.textFields["task.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    dragSheet(in: app)
    XCTAssertTrue(title.waitForNonExistence(timeout: 5), app.debugDescription)

    openTaskComposer(in: app)
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Keep this draft")
    let hide = app.buttons["Hide Keyboard"].firstMatch
    XCTAssertTrue(hide.waitForExistence(timeout: 3))
    hide.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    app.buttons["composer.cancel"].tap()
    let keep = app.buttons["Keep Editing"].firstMatch
    XCTAssertTrue(keep.waitForExistence(timeout: 5), app.debugDescription)
    keep.tap()
    dragSheet(in: app)
    XCTAssertTrue(keep.waitForExistence(timeout: 5), app.debugDescription)
    keep.tap()
    XCTAssertEqual(title.value as? String, "Keep this draft")
    app.buttons["composer.cancel"].tap()
    let discard = app.buttons["Discard Changes"].firstMatch
    XCTAssertTrue(discard.waitForExistence(timeout: 5), app.debugDescription)
    discard.tap()
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  private func dragSheet(in app: XCUIApplication) {
    let bar = app.navigationBars.containing(.button, identifier: "composer.cancel").firstMatch
    XCTAssertTrue(bar.exists)
    let grip = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0))
      .withOffset(CGVector(dx: 0, dy: -7))
    let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.76))
    grip.press(forDuration: 0.04, thenDragTo: lower, withVelocity: .fast, thenHoldForDuration: 0)
  }

  private func launchApp() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", "empty", "-personal-work-test-store", UUID().uuidString,
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    return app
  }

  private func createTask(in app: XCUIApplication) throws {
    openTaskComposer(in: app)
    let title = app.textFields["task.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Review paid invoices")
    app.buttons["task.editor.save"].tap()
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  private func openTaskComposer(in app: XCUIApplication) {
    let add = app.buttons["dock.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 8))
    add.tap()
    app.buttons["dock.task.create"].tap()
  }

  private func openTask(in app: XCUIApplication) throws {
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.tasks.'"))
      .containing(.staticText, identifier: "Review paid invoices").firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 8))
    row.tap()
  }
}
