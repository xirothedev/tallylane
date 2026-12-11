import Vision
import XCTest

@MainActor
final class SyntheticManualEntryUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated {
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func testNormalLaunchDoesNotExposeSyntheticEntry() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 10))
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
    XCTAssertEqual(amount.value as? String, "-120000")
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save transaction"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.direction"].value as? String,
      "Confirmed on acceptance")
    XCTAssertEqual(
      app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Selected")
    app.buttons["entry.back"].tap()
    for _ in 0..<4 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "-120000", "Back must keep the draft")
    amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
    amount.typeText(XCUIKeyboardKey.delete.rawValue + "1")
    XCTAssertEqual(amount.value as? String, "-120001")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.descendants(matching: .any)["entry.review.amount"].label.contains("-120001"))
    app.buttons["entry.back"].tap()
    app.buttons["entry.cancel"].tap()
    XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 5))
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
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    app.buttons["Done"].firstMatch.tapIfPresent()
    let direction = app.buttons["entry.direction"]
    scrollTo(direction, app: app)
    direction.tap()
    app.buttons["entry.direction.choice.inflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.income"].tap()
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save transaction"))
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
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save transaction"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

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
    XCTAssertEqual(amount.value as? String, "9223372036854775807")
    let amountCapture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    amountCapture.name = "boundary-amount-entry"
    amountCapture.lifetime = .keepAlways
    add(amountCapture)
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    XCTAssertTrue(app.buttons["entry.primaryAction"].label.contains("Save transaction"))
    app.buttons["entry.primaryAction"].tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.descendants(matching: .any)["entry.review.amount"].label.contains("9223372036854775807"))
    let previewCapture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    previewCapture.name = "boundary-amount-preview"
    previewCapture.lifetime = .keepAlways
    add(previewCapture)
    app.buttons["entry.back"].tap()
    for _ in 0..<8 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "9223372036854775807")
    // Tap near trailing edge so cursor is at end (center tap can land at start on iPad).
    let amountEnd = amount.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
    amountEnd.tap()
    amount.typeText(XCUIKeyboardKey.delete.rawValue + "8")
    XCTAssertEqual(amount.value as? String, "9223372036854775808")
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    XCTAssertTrue(primary.label.contains("Save transaction"))
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Second identical save is reachable but must show duplicate dialog (not silent duplicate).
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Save transaction"))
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
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    app.buttons["Done"].firstMatch.tapIfPresent()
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
    app.buttons["Done"].firstMatch.tapIfPresent()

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

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.waitForExistence(timeout: 5))
    XCTAssertEqual(primary.label, "Save transaction")
    primary.tap()

    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))

    // Explicitly select B candidate (not A).
    let candidateB = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "B note"))
      .firstMatch
    scrollTo(candidateB, app: app)
    candidateB.tap()

    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, app: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Overwrite preview"].waitForExistence(timeout: 5))

    // Localized labels must be readable (no raw keys).
    for label in [
      "Amount", "Direction", "Meaning", "Category", "Amount status", "Direction status",
      "Meaning status", "Category status",
    ] {
      let el = app.staticTexts[label]
      if !el.exists { scrollTo(el, app: app) }
      XCTAssertTrue(el.exists, "Expected localized label: \(label)")
    }
    let rawKeys = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "entry."))
    XCTAssertEqual(
      rawKeys.count, 0,
      "Raw localization keys visible: \((0..<rawKeys.count).map { rawKeys.element(boundBy: $0).label })"
    )

    // Rendered Before values (actual UI). Scroll to each row; Form is lazy.
    func assertValue(
      _ id: String, equals expected: String, file: StaticString = #filePath, line: UInt = #line
    ) {
      let el = app.descendants(matching: .any)[id].firstMatch
      scrollTo(el, app: app)
      XCTAssertTrue(el.exists, "Missing \(id)", file: file, line: line)
      let value = el.value as? String
      let scoped = el.descendants(matching: .staticText)[expected].exists
      XCTAssertTrue(
        value == expected || scoped,
        "Row \(id) accessibility value=\(String(describing: value)) expected=\(expected)",
        file: file, line: line)
    }
    func assertValueContains(
      _ id: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line
    ) {
      let el = app.descendants(matching: .any)[id].firstMatch
      scrollTo(el, app: app)
      XCTAssertTrue(el.exists, "Missing \(id)", file: file, line: line)
      let value = (el.value as? String) ?? ""
      let scoped = el.descendants(matching: .staticText).matching(
        NSPredicate(format: "label CONTAINS[c] %@", expected)
      ).firstMatch.exists
      XCTAssertTrue(
        value.contains(expected) || scoped, "Row \(id) value=\(value) missing \(expected)",
        file: file, line: line)
    }

    assertValue("entry.overwrite.before.amount", equals: "12.34 USD")
    assertValue("entry.overwrite.before.direction", equals: "Inflow")
    assertValue("entry.overwrite.before.meaning", equals: "Income")
    assertValue("entry.overwrite.before.category", equals: "B cat")
    assertValue("entry.overwrite.before.note", equals: "B note")
    assertValue("entry.overwrite.before.account", equals: "B acc")
    assertValue("entry.overwrite.before.source", equals: "B src")
    assertValueContains("entry.overwrite.before.date", "Dec 5, 2026")
    assertValue("entry.overwrite.before.timezone", equals: "Asia/Ho_Chi_Minh")

    // Rendered After values (actual UI). Scroll down to each row.
    assertValue("entry.overwrite.after.amount", equals: "12.34 USD")
    assertValue("entry.overwrite.after.direction", equals: "Inflow")
    assertValue("entry.overwrite.after.meaning", equals: "Income")
    assertValue("entry.overwrite.after.category", equals: "Not provided")
    assertValue("entry.overwrite.after.note", equals: "NEW note")
    assertValue("entry.overwrite.after.account", equals: "NEW acc")
    assertValue("entry.overwrite.after.source", equals: "Not provided")
    assertValueContains("entry.overwrite.after.date", "Dec 5, 2026")
    assertValue("entry.overwrite.after.timezone", equals: "Asia/Ho_Chi_Minh")

    let confirm = app.buttons["entry.duplicate.overwrite.confirm"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Faithful seam: only chosen candidate (B) revised; A unchanged.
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

  func testContextDisclosureStateProbeEnglish() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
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

  func testContextDisclosureStateProbeVietnamese() {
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

  func testSeededOverwritePreviewLocalizedLabels_Vietnamese() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "--synthetic-duplicate-seed",
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.waitForExistence(timeout: 5))
    primary.tap()

    XCTAssertTrue(app.navigationBars["Rà soát trùng lặp"].waitForExistence(timeout: 5))
    let candidateB = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "B note"))
      .firstMatch
    scrollTo(candidateB, app: app)
    candidateB.tap()
    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, app: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Xem trước ghi đè"].waitForExistence(timeout: 5))

    for label in [
      "Số tiền", "Chiều tiền", "Ý nghĩa", "Danh mục", "Trạng thái số tiền", "Trạng thái chiều tiền",
      "Trạng thái ý nghĩa", "Trạng thái danh mục",
    ] {
      let el = app.staticTexts[label]
      if !el.exists { scrollTo(el, app: app) }
      XCTAssertTrue(el.exists, "Expected localized label: \(label)")
    }
    let rawKeys = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "entry."))
    XCTAssertEqual(
      rawKeys.count, 0,
      "Raw localization keys visible: \((0..<rawKeys.count).map { rawKeys.element(boundBy: $0).label })"
    )

    let afterCat = app.descendants(matching: .any)["entry.overwrite.after.category"].firstMatch
    scrollTo(afterCat, app: app)
    XCTAssertEqual(afterCat.value as? String, "Chưa cung cấp")
    let afterSrc = app.descendants(matching: .any)["entry.overwrite.after.source"].firstMatch
    scrollTo(afterSrc, app: app)
    XCTAssertEqual(afterSrc.value as? String, "Chưa cung cấp")
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "overwrite-preview-localized-vi"
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testSourceClearToEmptyReachesOverwritePreviewAsEmpty() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "--synthetic-duplicate-source-clear-seed", "-debug-source-trace",
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()

    // Seeded draft: same key as candidate B, category="B cat", source="B src".
    let category = app.textFields["entry.category"]
    XCTAssertTrue(category.waitForExistence(timeout: 10))
    scrollTo(category, app: app)
    category.tap()
    category.clearAndType("")
    let catCleared = (category.value as? String) ?? ""
    let catPh = category.placeholderValue ?? "Category (optional)"
    XCTAssertTrue(
      catCleared.isEmpty || catCleared == catPh,
      "Category should be empty after clear, got: \(catCleared)")

    // Edit account (middle transition), then clear source.
    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    dismissKeyboardIfPresent(app)
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    let account = app.textFields["entry.account"]
    dismissKeyboardIfPresent(app)
    scrollTo(account, app: app)
    account.tap()
    account.clearAndType("NEW acc")
    XCTAssertEqual(account.value as? String, "NEW acc")

    let source = app.textFields["entry.source"]
    dismissKeyboardIfPresent(app)
    scrollTo(source, app: app)
    source.tap()
    source.clearAndType("")
    let srcCleared = (source.value as? String) ?? ""
    let srcPh = source.placeholderValue ?? "Import source (optional)"
    XCTAssertTrue(
      srcCleared.isEmpty || srcCleared == srcPh,
      "Source should be empty after clear, got: \(srcCleared)")

    // Dismiss keyboard and verify both still empty before save.
    dismissKeyboardIfPresent(app)
    scrollTo(category, app: app)
    let catAfterDismiss = (category.value as? String) ?? ""
    let traceEl = app.descendants(matching: .any)["entry.debug.sourceTrace"].firstMatch
    let tr = traceEl.exists ? ((traceEl.value as? String) ?? traceEl.label) : "missing"
    let catOk = catAfterDismiss.isEmpty || catAfterDismiss == catPh
    if !catOk {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "category-clear-failure"
      shot.lifetime = .keepAlways
      add(shot)
      let ax = XCTAttachment(string: String(app.debugDescription.prefix(8000)))
      ax.name = "category-clear-ax"
      ax.lifetime = .keepAlways
      add(ax)
    }
    XCTAssertTrue(
      catOk, "Category should remain empty after dismiss, got: \(catAfterDismiss) | trace=\(tr)")
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    scrollTo(source, app: app)
    let srcAfterDismiss = (source.value as? String) ?? ""
    let traceEl2 = app.descendants(matching: .any)["entry.debug.sourceTrace"].firstMatch
    let tr2 = traceEl2.exists ? ((traceEl2.value as? String) ?? traceEl2.label) : "missing"
    let srcOk = srcAfterDismiss.isEmpty || srcAfterDismiss == srcPh
    if !srcOk {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "source-clear-failure"
      shot.lifetime = .keepAlways
      add(shot)
      let ax = XCTAttachment(string: String(app.debugDescription.prefix(8000)))
      ax.name = "source-clear-ax"
      ax.lifetime = .keepAlways
      add(ax)
    }
    XCTAssertTrue(
      srcOk, "Source should remain empty after dismiss, got: \(srcAfterDismiss) | trace=\(tr2)")

    // Actual UI save -> duplicate -> overwrite preview.
    dismissKeyboardIfPresent(app)
    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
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

    let beforeSource = app.descendants(matching: .any)["entry.overwrite.before.source"].firstMatch
    scrollTo(beforeSource, app: app)
    XCTAssertTrue(beforeSource.exists)
    XCTAssertEqual(beforeSource.value as? String, "B src")
    let afterSource = app.descendants(matching: .any)["entry.overwrite.after.source"].firstMatch
    scrollTo(afterSource, app: app)
    XCTAssertTrue(afterSource.exists)
    XCTAssertEqual(afterSource.value as? String, "Not provided")

    let beforeCat = app.descendants(matching: .any)["entry.overwrite.before.category"].firstMatch
    scrollTo(beforeCat, app: app)
    XCTAssertTrue(beforeCat.exists)
    XCTAssertEqual(beforeCat.value as? String, "B cat")
    let afterCat = app.descendants(matching: .any)["entry.overwrite.after.category"].firstMatch
    scrollTo(afterCat, app: app)
    XCTAssertTrue(afterCat.exists)
    XCTAssertEqual(afterCat.value as? String, "Not provided")

    // Debug trace (lengths/order only, gated by -debug-source-trace). Preview path only; no commit.
    let trace = app.descendants(matching: .any)["entry.debug.sourceTrace"].firstMatch
    // Trace is at top of preview form; swipe down slightly to reveal if needed.
    for _ in 0..<3 where !trace.exists { app.swipeDown() }
    XCTAssertTrue(
      trace.waitForExistence(timeout: 5),
      "debug source trace must be present when -debug-source-trace is set")
    let tRaw = (trace.value as? String) ?? ""
    let t = tRaw.isEmpty ? trace.label : tRaw
    XCTAssertTrue(t.contains("makeOverwritePreview"), "trace missing makeOverwritePreview: \(t)")
    XCTAssertTrue(t.contains("sourceLen=0"), "trace missing sourceLen=0: \(t)")
    XCTAssertTrue(t.contains("catLen=0"), "trace missing catLen=0: \(t)")
  }

  func testSourceClearToEmptyCommitsToDraft() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()

    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("12,34")

    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    dismissKeyboardIfPresent(app)
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    let source = app.textFields["entry.source"]
    dismissKeyboardIfPresent(app)
    scrollTo(source, app: app)
    source.tap()
    source.typeText("B src")
    XCTAssertEqual(source.value as? String, "B src")
    source.clearAndType("")
    let cleared = (source.value as? String) ?? ""
    let placeholder = source.placeholderValue ?? "Import source (optional)"
    XCTAssertTrue(
      cleared.isEmpty || cleared == placeholder, "UI should be empty after clear, got: \(cleared)")

    // Dismiss keyboard and interact with another field, then verify model kept empty.
    dismissKeyboardIfPresent(app)
    let note = app.textFields["entry.note"]
    scrollTo(note, app: app)
    note.tap()
    note.typeText("x")

    dismissKeyboardIfPresent(app)
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    let sourceAfter = app.textFields["entry.source"]
    scrollTo(sourceAfter, app: app)
    let v = (sourceAfter.value as? String) ?? ""
    let ph = sourceAfter.placeholderValue ?? "Import source (optional)"
    XCTAssertTrue(
      v.isEmpty || v == ph, "Source should remain empty after dismiss/navigate, got: \(v)")
  }

  func testClearAndTypeReplacesAndClearsField() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let note = app.textFields["entry.note"]
    scrollTo(note, app: app)
    XCTAssertTrue(note.waitForExistence(timeout: 10))
    note.tap()
    note.typeText("A note")
    XCTAssertEqual(note.value as? String, "A note")
    note.clearAndType("B note")
    XCTAssertEqual(note.value as? String, "B note")
    note.clearAndType("")
    let v = (note.value as? String) ?? ""
    XCTAssertTrue(v.isEmpty || v == "Note", "Expected empty/placeholder, got: \(v)")
  }

  func testDuplicateOverwriteSelectsChosenCandidateAndShowsRenderedValues() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-debug-disclosure-state", "-AppleLanguages", "(en)",
      "-AppleLocale", "en_US",
    ]
    app.launch()

    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))

    // Record A (USD 12.34 = 1234 minor units, Vietnamese convention uses comma).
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
    let note = app.textFields["entry.note"]
    scrollTo(note, app: app)
    note.tap()
    note.typeText("A note")
    app.buttons["Done"].firstMatch.tapIfPresent()
    let category = app.textFields["entry.category"]
    scrollTo(category, app: app)
    category.tap()
    category.typeText("A cat")
    app.buttons["Done"].firstMatch.tapIfPresent()
    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    dismissKeyboardIfPresent(app)
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    let account = app.textFields["entry.account"]
    dismissKeyboardIfPresent(app)
    scrollTo(account, app: app)
    account.tap()
    account.typeText("A acc")
    app.buttons["Done"].firstMatch.tapIfPresent()
    let source = app.textFields["entry.source"]
    scrollTo(source, app: app)
    source.tap()
    source.typeText("A src")
    app.buttons["Done"].firstMatch.tapIfPresent()

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Record B (same economic key, different optional values) via add separately.
    scrollTo(note, app: app)
    note.tap()
    note.clearAndType("B note")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(category, app: app)
    category.tap()
    category.clearAndType("B cat")
    app.buttons["Done"].firstMatch.tapIfPresent()
    let disclosureB = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    dismissKeyboardIfPresent(app)
    scrollTo(disclosureB, app: app)
    ensureDisclosureExpanded(disclosureB, app: app)
    dismissKeyboardIfPresent(app)
    scrollTo(account, app: app)
    account.tap()
    account.clearAndType("B acc")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(source, app: app)
    source.tap()
    source.clearAndType("B src")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))
    let addSeparately = app.buttons["entry.duplicate.addSeparately"]
    scrollTo(addSeparately, app: app)
    addSeparately.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // New draft: same economic key, changed optional values (some empty/unavailable).
    scrollTo(note, app: app)
    note.tap()
    note.clearAndType("NEW note")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(category, app: app)
    category.tap()
    category.clearAndType("")
    app.buttons["Done"].firstMatch.tapIfPresent()
    let disclosure2 = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    dismissKeyboardIfPresent(app)
    scrollTo(disclosure2, app: app)
    ensureDisclosureExpanded(disclosure2, app: app)
    dismissKeyboardIfPresent(app)
    scrollTo(account, app: app)
    account.tap()
    account.clearAndType("NEW acc")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(source, app: app)
    source.tap()
    source.clearAndType("")
    app.buttons["Done"].firstMatch.tapIfPresent()

    scrollTo(primary, app: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Review duplicate"].waitForExistence(timeout: 5))

    // Explicitly select B candidate (not A).
    let candidateB = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "B note"))
      .firstMatch
    scrollTo(candidateB, app: app)
    candidateB.tap()

    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, app: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Overwrite preview"].waitForExistence(timeout: 5))

    // Rendered before/after values (row-scoped IDs, scrolled; lazy Form).
    func assertValue(
      _ id: String, equals expected: String, file: StaticString = #filePath, line: UInt = #line
    ) {
      let el = app.descendants(matching: .any)[id].firstMatch
      scrollTo(el, app: app)
      XCTAssertTrue(el.exists, "Missing \(id)", file: file, line: line)
      let value = el.value as? String
      let scoped = el.descendants(matching: .staticText)[expected].exists
      XCTAssertTrue(
        value == expected || scoped,
        "Row \(id) accessibility value=\(String(describing: value)) expected=\(expected)",
        file: file, line: line)
    }
    func assertValueContains(
      _ id: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line
    ) {
      let el = app.descendants(matching: .any)[id].firstMatch
      scrollTo(el, app: app)
      XCTAssertTrue(el.exists, "Missing \(id)", file: file, line: line)
      let value = (el.value as? String) ?? ""
      let scoped = el.descendants(matching: .staticText).matching(
        NSPredicate(format: "label CONTAINS[c] %@", expected)
      ).firstMatch.exists
      XCTAssertTrue(
        value.contains(expected) || scoped, "Row \(id) value=\(value) missing \(expected)",
        file: file, line: line)
    }
    func assertValueNotEmpty(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
      let el = app.descendants(matching: .any)[id].firstMatch
      scrollTo(el, app: app)
      XCTAssertTrue(el.exists, "Missing \(id)", file: file, line: line)
      let value = ((el.value as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      XCTAssertFalse(
        value.isEmpty || value == "—" || value == "Not provided" || value == "Chưa có",
        "Row \(id) unexpectedly empty: \(value)", file: file, line: line)
    }

    // Before (B) - explicit row-scoped values.
    assertValue("entry.overwrite.before.amount", equals: "12.34 USD")
    assertValue("entry.overwrite.before.direction", equals: "Inflow")
    assertValue("entry.overwrite.before.meaning", equals: "Income")
    assertValue("entry.overwrite.before.category", equals: "B cat")
    assertValue("entry.overwrite.before.note", equals: "B note")
    assertValue("entry.overwrite.before.account", equals: "B acc")
    assertValue("entry.overwrite.before.source", equals: "B src")
    assertValueNotEmpty("entry.overwrite.before.date")
    let tz = TimeZone.current.identifier
    assertValue("entry.overwrite.before.timezone", equals: tz)

    // After (NEW) - explicit row-scoped values.
    assertValue("entry.overwrite.after.amount", equals: "12.34 USD")
    assertValue("entry.overwrite.after.direction", equals: "Inflow")
    assertValue("entry.overwrite.after.meaning", equals: "Income")
    assertValue("entry.overwrite.after.category", equals: "Not provided")
    assertValue("entry.overwrite.after.note", equals: "NEW note")
    assertValue("entry.overwrite.after.account", equals: "NEW acc")
    assertValue("entry.overwrite.after.source", equals: "Not provided")
    assertValueNotEmpty("entry.overwrite.after.date")
    assertValue("entry.overwrite.after.timezone", equals: tz)

    // Empty/unavailable optional values: semantic row value is "Not provided" (asserted above and here).
    // Visual em dash is rendered by LabeledContent but row accessibilityValue overrides it, so a staticText "—" query is not a reliable AX proof.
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

    app.buttons["entry.duplicate.overwrite.confirm"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Faithful seam: only chosen candidate (B, now containing NEW note) revised; A unchanged.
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
    XCTAssertEqual(amount.value as? String, "-45000", "Reopen must restore the saved draft")
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    scrollTo(primary, app: app)
    XCTAssertTrue(primary.label.contains("Save transaction"))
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
    XCTAssertTrue(app.buttons["entry.date.done"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.descendants(matching: .any)["entry.date.picker"].exists)
    app.buttons["entry.date.done"].tap()
    XCTAssertTrue(date.waitForExistence(timeout: 5))
  }

  private func ensureDisclosureExpanded(
    _ disclosure: XCUIElement, app: XCUIApplication, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let account = app.textFields["entry.account"]
    // If account is already materialized, disclosure is expanded.
    if account.exists { return }
    // Scan form to materialize lazy children if already expanded but offscreen.
    for _ in 0..<4 { app.swipeUp() }
    if account.exists { return }
    for _ in 0..<8 { app.swipeDown() }
    if account.exists { return }
    // Not found after full scan: known initial state for this synthetic form is collapsed.
    scrollTo(disclosure, app: app)
    disclosure.tap()
    XCTAssertTrue(
      account.waitForExistence(timeout: 5),
      "entry.account should appear after expanding disclosure", file: file, line: line)
  }

  private func dismissKeyboardIfPresent(_ app: XCUIApplication) {
    guard app.keyboards.count > 0 else { return }
    let done = app.toolbars.buttons["Done"].firstMatch
    if done.exists && done.isHittable {
      done.tap()
    } else {
      let returnKey = app.keyboards.buttons["Return"].firstMatch
      if returnKey.exists && returnKey.isHittable { returnKey.tap() }
    }
    if app.keyboards.count > 0 {
      _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 2)
    }
  }
  private func scrollTo(
    _ element: XCUIElement, app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    if element.isHittable { return }
    // If it exists but is offscreen, nudge gently first (avoid jumping to top and losing position).
    if element.exists {
      for _ in 0..<4 where !element.isHittable { app.swipeUp() }
      if element.isHittable { return }
      for _ in 0..<8 where !element.isHittable { app.swipeDown() }
      if element.isHittable { return }
    }
    // Element not found or still not hittable: scan downward first (avoid sheet-dismiss by not jumping to top).
    for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    if element.isHittable { return }
    for _ in 0..<6 where !element.isHittable { app.swipeDown() }
    if !element.isHittable {
      let frame = element.frame
      let debug = [
        "element=\(element)",
        "exists=\(element.exists)",
        "isHittable=\(element.isHittable)",
        "frame=\(NSCoder.string(for: frame))",
        "appFrame=\(NSCoder.string(for: app.windows.firstMatch.frame))",
      ].joined(separator: "\n")
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "scrollTo-fail-(UUID().uuidString.prefix(6))"
      shot.lifetime = .keepAlways
      add(shot)
      let text = XCTAttachment(string: debug)
      text.name = "scrollTo-debug-(UUID().uuidString.prefix(6))"
      text.lifetime = .keepAlways
      add(text)
    }
    XCTAssertTrue(
      element.isHittable, "Element not hittable after scroll: \(element)", file: file, line: line)
  }

  /// The visible label is intentionally hidden from accessibility to avoid duplicate speech.
  /// Inspect the rendered synthetic text, but constrain it to the actual form cell.
  private func assertAmountIsInline(in app: XCUIApplication, field: XCUIElement) throws {
    let cell = app.cells.containing(.textField, identifier: "entry.amount").firstMatch
    XCTAssertTrue(cell.exists, "Amount field must belong to a form cell: \(app.debugDescription)")
    guard cell.exists else { return }
    let screenshot = XCUIScreen.main.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = "inline-amount-geometry"
    attachment.lifetime = .keepAlways
    add(attachment)
    let image = try XCTUnwrap(screenshot.image.cgImage)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .fast
    request.recognitionLanguages = ["en-US"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: image).perform([request])
    let screen = app.frame
    let cellFrame = cell.frame.insetBy(dx: -3, dy: -3)
    func visibleBox(for needle: String) throws -> CGRect {
      for observation in request.results ?? [] {
        guard let text = observation.topCandidates(1).first,
          let range = text.string.range(of: needle),
          let box = try text.boundingBox(for: range)?.boundingBox
        else { continue }
        let rect = CGRect(
          x: screen.minX + box.minX * screen.width,
          y: screen.minY + (1 - box.maxY) * screen.height,
          width: box.width * screen.width, height: box.height * screen.height)
        if cellFrame.contains(rect) { return rect }
      }
      throw NSError(
        domain: "SyntheticAmountLayout", code: 1,
        userInfo: [
          NSLocalizedDescriptionKey: "Could not locate rendered \"\(needle)\" inside \(cell.frame)"
        ])
    }
    let label = try visibleBox(for: "Amount")
    let value = try visibleBox(for: "120000")
    let fieldFrame = field.frame.insetBy(dx: -3, dy: -3)
    XCTAssertTrue(
      cellFrame.contains(field.frame), "The editable field must remain inside its form cell")
    XCTAssertTrue(
      fieldFrame.contains(value), "The full entered value must be visible inside its text field")
    XCTAssertLessThanOrEqual(
      label.maxX, field.frame.minX + 3, "The label must not overlap the editable field")
    XCTAssertLessThan(label.maxX, value.minX, "The label and displayed amount must not overlap")
    let overlap = min(label.maxY, value.maxY) - max(label.minY, value.minY)
    XCTAssertGreaterThan(
      overlap, min(label.height, value.height) * 0.4,
      "The label and displayed amount must occupy the same row")
    print(
      "Synthetic amount geometry: cell=\(cell.frame), field=\(field.frame), label=\(label), value=\(value)"
    )
  }
}

extension XCUIElement {
  fileprivate func tapIfPresent() {
    if exists && isHittable { tap() }
  }

  fileprivate func clearAndType(_ text: String, file: StaticString = #filePath, line: UInt = #line)
  {
    func isEmptyValue(_ s: String) -> Bool {
      if s.isEmpty { return true }
      let ph = placeholderValue ?? ""
      return !ph.isEmpty && s == ph
    }
    func read() -> String { (value as? String) ?? "" }

    if !exists { tap() }
    let current = read()
    if !isEmptyValue(current) {
      // Select all then replace/delete in one interaction (avoids caret-position flakiness).
      tap()
      let app = XCUIApplication()
      press(forDuration: 1.0)
      let selectAll = app.menuItems["Select All"]
      let selectAllVi = app.menuItems["Chọn tất cả"]
      if selectAll.waitForExistence(timeout: 1.5) {
        selectAll.tap()
      } else if selectAllVi.exists {
        selectAllVi.tap()
      } else {
        // Fallback: triple-tap selects line/paragraph in text fields.
        tap(withNumberOfTaps: 3, numberOfTouches: 1)
        if selectAll.waitForExistence(timeout: 0.5) {
          selectAll.tap()
        } else if selectAllVi.exists {
          selectAllVi.tap()
        }
      }
      if text.isEmpty {
        typeText(XCUIKeyboardKey.delete.rawValue)
        let cleared = read()
        if !isEmptyValue(cleared) {
          // Last resort: delete remaining chars.
          let remaining = cleared.count
          if remaining > 0 {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: remaining + 2))
          }
        }
        let finalVal = read()
        XCTAssertTrue(
          isEmptyValue(finalVal), "Expected field cleared before typing, got: \(finalVal)",
          file: file, line: line)
        return
      } else {
        typeText(text)
        let actual = read()
        if actual != text {
          // Selection may have failed; recover by clearing and typing once.
          tap()
          press(forDuration: 1.0)
          if selectAll.waitForExistence(timeout: 1.0) {
            selectAll.tap()
          } else if selectAllVi.exists {
            selectAllVi.tap()
          } else {
            tap(withNumberOfTaps: 3, numberOfTouches: 1)
          }
          typeText(XCUIKeyboardKey.delete.rawValue)
          let cleared = read()
          if !isEmptyValue(cleared) {
            let remaining = cleared.count
            if remaining > 0 {
              typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: remaining + 2))
            }
          }
          typeText(text)
        }
        let finalActual = read()
        XCTAssertEqual(
          finalActual, text, "Expected exact replacement after typing, got: \(finalActual)",
          file: file, line: line)
        return
      }
    }

    if !text.isEmpty {
      tap()
      typeText(text)
      let actual = read()
      XCTAssertEqual(
        actual, text, "Expected exact replacement after typing, got: \(actual)", file: file,
        line: line)
    } else {
      let actual = read()
      XCTAssertTrue(
        isEmptyValue(actual), "Expected empty value after clear, got: \(actual)", file: file,
        line: line)
    }
  }
}
