import Vision
import XCTest

extension SyntheticManualEntryUITests {

  func testLongBoundaryAmountRetainsFocusAndDraft() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("9223372036854775807")
    XCTAssertEqual(amount.value as? String, "9.223.372.036.854.775.807")
    captureBoundary("boundary-amount-entry")
    dismissKeyboardIfPresent(app)
    // Missing direction/meaning: primary action saves draft (not complete).
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save draft"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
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
    XCTAssertTrue(
      app.descendants(matching: .any)["entry.review.amount"].label.contains(
        "9.223.372.036.854.775.807")
        || app.descendants(matching: .any)["entry.review.amount"].label.contains(
          "9223372036854775807")
    )
    captureBoundary("boundary-amount-preview")
    app.buttons["entry.back"].tap()
    for _ in 0..<8 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "9.223.372.036.854.775.807")
    // Tap near trailing edge so cursor is at end (center tap can land at start on iPad).
    let amountEnd = amount.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
    amountEnd.tap()
    amount.typeText(XCUIKeyboardKey.delete.rawValue + "8")
    XCTAssertEqual(amount.value as? String, "9.223.372.036.854.775.808")
    dismissKeyboardIfPresent(app)
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    app.buttons["entry.primaryAction"].tap()
    // overflow/malformed for completion; no completed record accepted
    XCTAssertFalse(app.staticTexts["Accepted in test memory"].exists)
  }

  func testRepeatedSaveShowsDuplicateDialogAndCancelPreservesDraft() {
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

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Preview test entry"))
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Second identical save is reachable but must show duplicate dialog (not silent duplicate).
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Preview test entry"))
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["entry.duplicate.addSeparately"].exists)
    XCTAssertTrue(app.buttons["entry.duplicate.overwrite"].exists)
    app.buttons["entry.duplicate.cancel"].tap()

    // Cancel keeps draft; a real edit clears saved feedback.
    XCTAssertTrue(amount.waitForExistence(timeout: 5))
    let savedLabel = app.staticTexts["entry.saved"]
    XCTAssertTrue(savedLabel.exists)
    let meaningEdit = app.buttons["entry.meaning"]
    scrollTo(meaningEdit, app: app)
    meaningEdit.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    let disappears = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"), object: savedLabel)
    XCTAssertEqual(
      XCTWaiter.wait(for: [disappears], timeout: 3), .completed,
      "Editing after duplicate cancel must clear stale saved feedback")
  }

  func testDuplicateDialogAddSeparatelyCompletesAndKeepsSaved() {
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

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Same values again: duplicate dialog, choose add separately.
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
    let addSeparately = app.buttons["entry.duplicate.addSeparately"]
    scrollTo(addSeparately, app: app)
    addSeparately.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func testDuplicateDialogOverwritePreviewAndConfirm() {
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

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Change a non-economic field; same amount/direction/meaning => possible duplicate.
    let note = app.textFields["entry.note"]
    scrollTo(note, app: app)
    note.tap()
    note.typeText("updated note")
    dismissKeyboardIfPresent(app)

    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, app: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Overwrite preview"].waitForExistence(timeout: 5))
    let beforeHeader = app.staticTexts["Before"]
    XCTAssertTrue(beforeHeader.waitForExistence(timeout: 5))
    let afterHeader = app.staticTexts["After"]
    scrollTo(afterHeader, app: app)
    XCTAssertTrue(afterHeader.exists)
    app.buttons["entry.duplicate.overwrite.confirm"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func testSeededDuplicateOverwriteExercisesActualUIAndCommit() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "--synthetic-duplicate-seed",
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    openSeededOverwritePreview(app)
    assertEnglishOverwriteLabels(app)
    assertSeededOverwriteValues(app)
    confirmOverwrite(app)
    assertSeededOverwriteRecords(app)
  }

  func openSeededOverwritePreview(_ app: XCUIApplication) {
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.waitForExistence(timeout: 5))
    XCTAssertEqual(primary.label, "Preview test entry")
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
    let candidateB = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "B note"))
      .firstMatch
    scrollTo(candidateB, app: app)
    candidateB.tap()
    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, app: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Overwrite preview"].waitForExistence(timeout: 5))
  }

  func assertEnglishOverwriteLabels(_ app: XCUIApplication) {
    for label in [
      "Amount", "Direction", "Meaning", "Category", "Amount status", "Direction status",
      "Meaning status", "Category status",
    ] {
      let element = app.staticTexts[label]
      if !element.exists { scrollTo(element, app: app) }
      XCTAssertTrue(element.exists, "Expected localized label: \(label)")
    }
    let rawKeys = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "entry."))
    let visibleRawKeys = (0..<rawKeys.count).map { rawKeys.element(boundBy: $0).label }
    XCTAssertEqual(rawKeys.count, 0, "Raw localization keys visible: \(visibleRawKeys)")
  }

  func assertSeededOverwriteValues(_ app: XCUIApplication) {
    assertValue("entry.overwrite.before.amount", equals: "12.34 USD", app: app)
    assertValue("entry.overwrite.before.direction", equals: "Inflow", app: app)
    assertValue("entry.overwrite.before.meaning", equals: "Income", app: app)
    assertValue("entry.overwrite.before.category", equals: "B cat", app: app)
    assertValue("entry.overwrite.before.note", equals: "B note", app: app)
    assertValue("entry.overwrite.before.account", equals: "B acc", app: app)
    assertValue("entry.overwrite.before.source", equals: "B src", app: app)
    // The preview shows the stored local time; the zone itself is checked on the saved records.
    assertValueContains("entry.overwrite.before.date", "Dec 5, 2026", app: app)
    assertValueContains("entry.overwrite.before.date", "9:30", app: app)
    assertValue("entry.overwrite.after.amount", equals: "12.34 USD", app: app)
    assertValue("entry.overwrite.after.direction", equals: "Inflow", app: app)
    assertValue("entry.overwrite.after.meaning", equals: "Income", app: app)
    assertValue("entry.overwrite.after.category", equals: "Not provided", app: app)
    assertValue("entry.overwrite.after.note", equals: "NEW note", app: app)
    assertValue("entry.overwrite.after.account", equals: "NEW acc", app: app)
    assertValue("entry.overwrite.after.source", equals: "Not provided", app: app)
    assertValueContains("entry.overwrite.after.date", "Dec 5, 2026", app: app)
    assertValueContains("entry.overwrite.after.date", "9:30", app: app)
  }

  func confirmOverwrite(_ app: XCUIApplication) {
    let confirm = app.buttons["entry.duplicate.overwrite.confirm"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func assertSeededOverwriteRecords(_ app: XCUIApplication) {
    let recordA = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "note=A note", "v=1")
    ).firstMatch
    scrollTo(recordA, app: app)
    XCTAssertTrue(recordA.exists)
    XCTAssertTrue(recordA.label.contains("cat=A cat"))
    XCTAssertTrue(recordA.label.contains("account=A acc"))
    XCTAssertTrue(recordA.label.contains("source=A src"))
    XCTAssertTrue(recordA.label.contains("revisions=0"))
    XCTAssertTrue(recordA.label.contains("amount=12.34 USD"))
    XCTAssertTrue(recordA.label.contains("tz=Asia/Ho_Chi_Minh"))
    let recordB = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "note=NEW note", "v=2")
    ).firstMatch
    scrollTo(recordB, app: app)
    XCTAssertTrue(recordB.exists)
    XCTAssertTrue(recordB.label.contains("cat=<empty>"))
    XCTAssertTrue(recordB.label.contains("account=NEW acc"))
    XCTAssertTrue(recordB.label.contains("source=<empty>"))
    XCTAssertTrue(recordB.label.contains("revisions=1"))
    XCTAssertTrue(recordB.label.contains("amount=12.34 USD"))
    XCTAssertTrue(recordB.label.contains("tz=Asia/Ho_Chi_Minh"))
  }

  func testReopeningContextKeepsAccountAndSourceAvailable() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()
    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
    scrollTo(disclosure, app: app)
    // Known initial state is collapsed (fresh form). Expand.
    disclosure.tap()
    let account = app.textFields["entry.account"]
    let source = app.textFields["entry.source"]
    XCTAssertTrue(
      account.waitForExistence(timeout: 5), "entry.account should appear after expansion")
    scrollTo(source, app: app)
    XCTAssertTrue(source.exists, "entry.source identifier should be present after expansion")
    // Collapse then expand again to confirm toggle works and IDs remain intact.
    scrollTo(disclosure, app: app)
    disclosure.tap()  // collapse
    // Do not infer collapsed from lazy child absence.
    scrollTo(disclosure, app: app)
    disclosure.tap()  // expand
    scrollTo(account, app: app)
    XCTAssertTrue(
      account.waitForExistence(timeout: 5), "entry.account should appear after re-expansion")
    scrollTo(source, app: app)
    XCTAssertTrue(source.exists, "entry.source identifier should be present after re-expansion")
  }

  func captureBoundary(_ name: String) {
    let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    capture.name = name
    capture.lifetime = .keepAlways
    add(capture)
  }
}
