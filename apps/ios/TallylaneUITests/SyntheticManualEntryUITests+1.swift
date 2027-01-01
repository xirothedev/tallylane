import Vision
import XCTest

extension SyntheticManualEntryUITests {

  func testNormalLaunchDoesNotExposeSyntheticEntry() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    XCTAssertTrue(app.navigationBars["Overview"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.textFields["entry.amount"].exists)
    XCTAssertFalse(app.buttons["entry.primaryAction"].exists)
  }

  func testEnglishSyntheticPreviewAndCancel() throws {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-debug-disclosure-state", "-AppleLanguages", "(en)",
      "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Synthetic data only"].exists)
    amount.tap()
    amount.typeText("-120000")
    XCTAssertEqual(amount.value as? String, "-120.000")
    // Submit through the field even if the iPad software keyboard is offscreen.
    amount.typeText("\n")
    try assertAmountIsInline(in: app, field: amount)
    XCTAssertEqual(amount.label, "Amount, required")
    // Incomplete (meaning unresolved) shows Save draft; saving draft keeps values.
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save draft"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Preview test entry"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.direction"].value as? String,
      "Confirmed on acceptance")
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Selected")
    app.buttons["entry.back"].tap()
    for _ in 0..<4 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "-120.000", "Back must keep the draft")
    amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
    amount.typeText(XCUIKeyboardKey.delete.rawValue + "1")
    XCTAssertEqual(amount.value as? String, "-120.001")
    dismissKeyboardIfPresent(app)
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.descendants(matching: .any)["entry.review.amount"].label.contains("-120.001"))
    app.buttons["entry.back"].tap()
    app.buttons["entry.cancel"].tap()
    // The amount changed after the last saved draft, so leaving asks first.
    let discard = app.alerts.buttons["Discard Changes"].firstMatch
    XCTAssertTrue(discard.waitForExistence(timeout: 5))
    discard.tap()
    XCTAssertTrue(app.navigationBars["Overview"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Accepted in test memory"].exists)
  }

  func testInvalidAmountCannotPreview() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("--1")
    dismissKeyboardIfPresent(app)
    // Incomplete/malformed input saves as draft, never as completed transaction.
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save draft"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertFalse(app.navigationBars["Preview"].exists)
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Accepted in test memory"].exists)
  }

  func testValidSyntheticEntryCanBeAcceptedInMemory() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("120000")
    dismissKeyboardIfPresent(app)
    let direction = app.buttons["entry.direction"]
    scrollTo(direction, app: app)
    direction.tap()
    app.buttons["entry.direction.choice.inflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.income"].tap()
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Preview test entry"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    let accept = app.buttons["entry.save"]
    let back = app.buttons["entry.back"]
    XCTAssertTrue(accept.isHittable, "Test acceptance should be available in the top toolbar")
    XCTAssertTrue(back.isHittable)
    XCTAssertEqual(app.buttons.matching(identifier: "entry.save").count, 1)
    XCTAssertEqual(accept.label, "Accept test entry")
    XCTAssertEqual(back.label, "Back to edit")
    // Toolbar placement: accept and back share the same navigation bar row, accept trailing.
    XCTAssertLessThan(
      abs(accept.frame.midY - back.frame.midY), max(accept.frame.height, back.frame.height))
    XCTAssertGreaterThan(accept.frame.minX, back.frame.maxX)
    XCTAssertTrue(
      app.staticTexts["This test stays in memory and does not save a real transaction."].exists)
    accept.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
    app.buttons["entry.cancel"].tap()
    app.buttons["navigation.transactions"].tap()
    let recorded = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'transactions.recorded.'")
    ).firstMatch
    XCTAssertTrue(recorded.waitForExistence(timeout: 5))
    XCTAssertTrue(recorded.label.contains("Inflow"), recorded.label)
    recorded.tap()
    XCTAssertTrue(app.navigationBars["Transaction details"].waitForExistence(timeout: 5))
    let movement = app.descendants(matching: .any)["transactions.recorded.direction"]
    XCTAssertTrue((movement.label + (movement.value as? String ?? "")).contains("Inflow"))
    let meaningRow = app.descendants(matching: .any)["transactions.recorded.meaning"]
    XCTAssertTrue((meaningRow.label + (meaningRow.value as? String ?? "")).contains("Income"))
  }

  func testIndependentReviewControls() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("-120000")
    dismissKeyboardIfPresent(app)
    let direction = app.buttons["entry.direction"]
    scrollTo(direction, app: app)
    XCTAssertEqual(direction.value as? String, "Suggested, not yet confirmed")
    XCTAssertTrue(direction.label.contains("Direction"))
    XCTAssertTrue(direction.label.contains("Outflow"))
    direction.tap()
    app.buttons["entry.direction.choice.outflow"].tap()
    XCTAssertEqual(direction.value as? String, "Selected")
    let meaning = app.buttons["entry.meaning"]
    XCTAssertEqual(meaning.value as? String, "Needs review")
    XCTAssertTrue(meaning.label.contains("Meaning"))
    XCTAssertTrue(meaning.label.contains("Unresolved"))
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    XCTAssertEqual(meaning.value as? String, "Selected")
    let preview = app.buttons["entry.primaryAction"]
    scrollTo(preview, app: app)
    preview.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.amount"].value as? String,
      "Confirmed on acceptance")
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.direction"].value as? String, "Selected")
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Selected")
  }

  func testIncompleteMeaningSavesDraftAndCannotCompleteUntilResolved() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("-120000")
    dismissKeyboardIfPresent(app)
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save draft"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Accepted in test memory"].exists)
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Preview test entry"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }
}
