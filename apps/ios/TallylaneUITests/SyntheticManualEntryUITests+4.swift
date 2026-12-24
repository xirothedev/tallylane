import Vision
import XCTest

extension SyntheticManualEntryUITests {

  func testDuplicateOverwriteSelectsChosenCandidateAndShowsRenderedValues() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-debug-disclosure-state", "-AppleLanguages", "(en)",
      "-AppleLocale", "en_US",
    ]
    app.launch()
    recordFirstUSDIncome(app)
    recordSecondUSDIncomeSeparately(app)
    reviseDraftForOverwrite(app)
    openChosenCandidateOverwrite(app)
    assertChosenOverwritePreview(app)
    confirmChosenOverwrite(app)
    assertChosenOverwriteRecords(app)
  }

  func recordFirstUSDIncome(_ app: XCUIApplication) {
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    let currency = app.descendants(matching: .any)["entry.currency"].firstMatch
    scrollTo(currency, app: app)
    currency.tap()
    app.buttons["USD"].tap()
    scrollTo(amount, app: app)
    amount.tap()
    amount.typeText("12,34")
    app.buttons["Done"].firstMatch.tapIfPresent()
    let direction = app.buttons["entry.direction"]
    scrollTo(direction, app: app)
    direction.tap()
    app.buttons["entry.direction.choice.inflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.income"].tap()
    fillOptionalFields(
      app,
      values: OptionalFields(
        note: "A note", category: "A cat", account: "A acc", source: "A src"))
    saveCompletedPreview(app)
  }

  struct OptionalFields {
    let note: String
    let category: String
    let account: String
    let source: String
  }

  func fillOptionalFields(
    _ app: XCUIApplication, values: OptionalFields, replacing: Bool = false
  ) {
    let note = app.textFields["entry.note"]
    scrollTo(note, app: app)
    note.tap()
    if replacing { note.clearAndType(values.note) } else { note.typeText(values.note) }
    app.buttons["Done"].firstMatch.tapIfPresent()
    let category = app.textFields["entry.category"]
    scrollTo(category, app: app)
    category.tap()
    if replacing {
      category.clearAndType(values.category)
    } else {
      category.typeText(values.category)
    }
    app.buttons["Done"].firstMatch.tapIfPresent()
    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    dismissKeyboardIfPresent(app)
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    let account = app.textFields["entry.account"]
    dismissKeyboardIfPresent(app)
    scrollTo(account, app: app)
    account.tap()
    if replacing { account.clearAndType(values.account) } else { account.typeText(values.account) }
    app.buttons["Done"].firstMatch.tapIfPresent()
    let source = app.textFields["entry.source"]
    scrollTo(source, app: app)
    source.tap()
    if replacing { source.clearAndType(values.source) } else { source.typeText(values.source) }
    app.buttons["Done"].firstMatch.tapIfPresent()
  }

  func saveCompletedPreview(_ app: XCUIApplication) {
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func recordSecondUSDIncomeSeparately(_ app: XCUIApplication) {
    fillOptionalFields(
      app,
      values: OptionalFields(note: "B note", category: "B cat", account: "B acc", source: "B src"),
      replacing: true)
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
    let addSeparately = app.buttons["entry.duplicate.addSeparately"]
    scrollTo(addSeparately, app: app)
    addSeparately.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func reviseDraftForOverwrite(_ app: XCUIApplication) {
    fillOptionalFields(
      app, values: OptionalFields(note: "NEW note", category: "", account: "NEW acc", source: ""),
      replacing: true)
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
  }

  func openChosenCandidateOverwrite(_ app: XCUIApplication) {
    let candidateB = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "B note"))
      .firstMatch
    scrollTo(candidateB, app: app)
    candidateB.tap()
    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, app: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Overwrite preview"].waitForExistence(timeout: 5))
  }

  func assertChosenOverwritePreview(_ app: XCUIApplication) {
    assertOverwriteSide(
      app, prefix: "before",
      values: OptionalFields(note: "B note", category: "B cat", account: "B acc", source: "B src"))
    assertOverwriteSide(
      app, prefix: "after",
      values: OptionalFields(
        note: "NEW note", category: "Not provided", account: "NEW acc", source: "Not provided"))
    let beforeCat = app.descendants(matching: .any)["entry.overwrite.before.category"].firstMatch
    scrollTo(beforeCat, app: app)
    XCTAssertEqual(beforeCat.value as? String, "B cat")
    let afterCat = app.descendants(matching: .any)["entry.overwrite.after.category"].firstMatch
    scrollTo(afterCat, app: app)
    XCTAssertEqual(afterCat.value as? String, "Not provided")
    let afterSrc = app.descendants(matching: .any)["entry.overwrite.after.source"].firstMatch
    scrollTo(afterSrc, app: app)
    XCTAssertEqual(afterSrc.value as? String, "Not provided")
    let previewShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    previewShot.name = "overwrite-preview-after-empty-optional-visual-review"
    previewShot.lifetime = .keepAlways
    add(previewShot)
  }

  func assertOverwriteSide(
    _ app: XCUIApplication, prefix: String, values: OptionalFields
  ) {
    assertValue("entry.overwrite.\(prefix).amount", equals: "12.34 USD", app: app)
    assertValue("entry.overwrite.\(prefix).direction", equals: "Inflow", app: app)
    assertValue("entry.overwrite.\(prefix).meaning", equals: "Income", app: app)
    assertValue("entry.overwrite.\(prefix).category", equals: values.category, app: app)
    assertValue("entry.overwrite.\(prefix).note", equals: values.note, app: app)
    assertValue("entry.overwrite.\(prefix).account", equals: values.account, app: app)
    assertValue("entry.overwrite.\(prefix).source", equals: values.source, app: app)
    assertValueNotEmpty("entry.overwrite.\(prefix).date", app: app)
    assertValue("entry.overwrite.\(prefix).timezone", equals: TimeZone.current.identifier, app: app)
  }

  func confirmChosenOverwrite(_ app: XCUIApplication) {
    app.buttons["entry.duplicate.overwrite.confirm"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func assertChosenOverwriteRecords(_ app: XCUIApplication) {
    let recordA = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "note=A note", "v=1")
    ).firstMatch
    scrollTo(recordA, app: app)
    XCTAssertTrue(recordA.exists)
    XCTAssertTrue(recordA.label.contains("cat=A cat"))
    XCTAssertTrue(recordA.label.contains("account=A acc"))
    XCTAssertTrue(recordA.label.contains("source=A src"))
    XCTAssertTrue(recordA.label.contains("revisions=0"))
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
  }

  func testDraftSaveReopenEditAndCompleteShowsSavedRegression() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("-45000")
    app.buttons["Done"].firstMatch.tapIfPresent()

    // Save incomplete draft (meaning unresolved) - no completed transaction.
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Save draft"))
    primary.tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["entry.saved"].exists)

    // Draft appears as Work/Inbox test items inside this synthetic screen.
    let workItem = app.descendants(matching: .any)["entry.drafts.workItem"]
    let draftOpen = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'entry.draft.open.'")
    ).firstMatch
    scrollTo(draftOpen, app: app)
    XCTAssertTrue(workItem.exists)
    XCTAssertTrue(draftOpen.exists)

    // Edit away from saved draft, then reopen it from Inbox list.
    for _ in 0..<8 where !amount.isHittable { app.swipeDown() }
    amount.tap()
    amount.typeText("7")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(draftOpen, app: app)
    draftOpen.tap()

    // Reopened draft restores saved raw amount; edit it and complete.
    for _ in 0..<8 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "-45.000", "Reopen must restore the saved draft")
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Preview test entry"))
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.direction"].value as? String,
      "Confirmed on acceptance")
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Selected")
    app.buttons["entry.save"].tap()

    // Preview acceptance completes the transaction (regression: entry.saved shown).
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["entry.draft.saved"].exists)
    XCTAssertFalse(app.descendants(matching: .any)["entry.drafts.workItem"].exists)
  }

  func testRequiredAmountOptionalNoteAndDateEditor() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    XCTAssertEqual(amount.label, "Amount, required")
    let note = app.textFields["entry.note"]
    scrollTo(note, app: app)
    XCTAssertEqual(note.label, "Note")
    let date = app.buttons["entry.date.edit"]
    scrollTo(date, app: app)
    date.tap()
    XCTAssertTrue(app.descendants(matching: .any)["entry.date.picker"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["entry.date.done"].exists)
    app.dismissTopSheet()
    XCTAssertTrue(date.waitForExistence(timeout: 5))
  }
}
