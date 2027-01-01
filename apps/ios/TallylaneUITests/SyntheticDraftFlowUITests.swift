import XCTest

@MainActor
final class SyntheticDraftFlowUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated {
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func testSavedDraftIsReachableFromWorkAndInboxAfterLeavingForm() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()

    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("120000\n")
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Save draft"), primary.label)
    primary.tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))

    // Leaving the form keeps the draft reachable from the shell.
    app.buttons["entry.cancel"].tap()
    app.openWork()
    let draftWork = app.buttons["work.row.draftCompletion"]
    XCTAssertTrue(draftWork.waitForExistence(timeout: 10))

    app.buttons["work.filters"].tap()
    let hasDueDate = app.descendants(matching: .any)["Has Due Date"].firstMatch
    XCTAssertTrue(hasDueDate.waitForExistence(timeout: 5))
    hasDueDate.tap()
    XCTAssertTrue(draftWork.waitForExistence(timeout: 5), "Task filters must keep the draft action")

    draftWork.tap()
    let openDraft = draftButton(in: app, prefix: "entry.draft.open.")
    XCTAssertTrue(openDraft.waitForExistence(timeout: 5))
    openDraft.tap()
    XCTAssertEqual(app.textFields["entry.amount"].value as? String, "120.000")

    app.buttons["entry.cancel"].tap()
    app.buttons["navigation.inbox"].tap()
    let inboxDraft = draftButton(in: app, prefix: "inbox.row.draft.")
    XCTAssertTrue(inboxDraft.waitForExistence(timeout: 5))
    inboxDraft.tap()
    XCTAssertTrue(app.textFields["entry.amount"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.textFields["entry.amount"].value as? String, "120.000")
  }

  func testDraftCompletionEntriesAreAbsentWithoutDrafts() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    app.openWork()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["work.row.draftCompletion"].exists)

    app.buttons["navigation.inbox"].tap()
    XCTAssertFalse(draftButton(in: app, prefix: "inbox.row.draft.").exists)
  }

  /// One entry per saved draft is shown, even after several saves.
  func testRepeatedDraftSavesKeepOneWorkAndInboxEntry() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("50000\n")
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
    scrollTo(primary, app: app)
    primary.tap()

    app.buttons["entry.cancel"].tap()
    app.openWork()
    XCTAssertTrue(app.buttons["work.row.draftCompletion"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.buttons.matching(identifier: "work.row.draftCompletion").count, 1)
    app.buttons["navigation.inbox"].tap()
    XCTAssertEqual(
      app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "inbox.row.draft."))
        .count, 1)
  }

  private func draftButton(in app: XCUIApplication, prefix: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
  }

  private func scrollTo(
    _ element: XCUIElement, app: XCUIApplication, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    var attempts = 0
    while !element.isHittable && attempts < 12 {
      app.swipeUp()
      attempts += 1
    }
    XCTAssertTrue(
      element.isHittable, "Could not reach \(element) after scrolling", file: file, line: line)
  }
}
