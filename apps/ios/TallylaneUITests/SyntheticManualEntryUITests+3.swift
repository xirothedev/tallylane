import Vision
import XCTest

extension SyntheticManualEntryUITests {

  func testSeededOverwritePreviewLocalizedLabelsVietnamese() {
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
      let element = app.staticTexts[label]
      if !element.exists { scrollTo(element, app: app) }
      XCTAssertTrue(element.exists, "Expected localized label: \(label)")
    }
    let rawKeys = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "entry."))
    let visibleRawKeys = (0..<rawKeys.count).map { rawKeys.element(boundBy: $0).label }
    XCTAssertEqual(rawKeys.count, 0, "Raw localization keys visible: \(visibleRawKeys)")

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
    clearSeededCategoryAndSource(app)
    assertClearedFieldsRemainEmpty(app)
    openClearedSourceOverwritePreview(app)
    assertClearedOverwriteValues(app)
    assertSourceClearTrace(app)
  }

  func clearSeededCategoryAndSource(_ app: XCUIApplication) {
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
  }

  func attachClearFailure(_ app: XCUIApplication, name: String) {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
    let accessibilityDump = XCTAttachment(string: String(app.debugDescription.prefix(8000)))
    accessibilityDump.name = name.replacingOccurrences(of: "failure", with: "ax")
    accessibilityDump.lifetime = .keepAlways
    add(accessibilityDump)
  }

  func assertClearedFieldsRemainEmpty(_ app: XCUIApplication) {
    let category = app.textFields["entry.category"]
    let catPh = category.placeholderValue ?? "Category (optional)"
    dismissKeyboardIfPresent(app)
    scrollTo(category, app: app)
    let catAfterDismiss = (category.value as? String) ?? ""
    let traceEl = app.descendants(matching: .any)["entry.debug.sourceTrace"].firstMatch
    let traceText = traceEl.exists ? ((traceEl.value as? String) ?? traceEl.label) : "missing"
    let catOk = catAfterDismiss.isEmpty || catAfterDismiss == catPh
    if !catOk { attachClearFailure(app, name: "category-clear-failure") }
    XCTAssertTrue(
      catOk,
      "Category should remain empty after dismiss, got: \(catAfterDismiss) | trace=\(traceText)")
    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    scrollTo(disclosure, app: app)
    ensureDisclosureExpanded(disclosure, app: app)
    let source = app.textFields["entry.source"]
    scrollTo(source, app: app)
    let srcAfterDismiss = (source.value as? String) ?? ""
    let srcPh = source.placeholderValue ?? "Import source (optional)"
    let traceEl2 = app.descendants(matching: .any)["entry.debug.sourceTrace"].firstMatch
    let traceTextAfter =
      traceEl2.exists ? ((traceEl2.value as? String) ?? traceEl2.label) : "missing"
    let srcOk = srcAfterDismiss.isEmpty || srcAfterDismiss == srcPh
    if !srcOk { attachClearFailure(app, name: "source-clear-failure") }
    XCTAssertTrue(
      srcOk,
      "Source should remain empty after dismiss, got: \(srcAfterDismiss) | trace=\(traceTextAfter)")
  }

  func openClearedSourceOverwritePreview(_ app: XCUIApplication) {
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
  }

  func assertClearedOverwriteValues(_ app: XCUIApplication) {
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
  }

  func assertSourceClearTrace(_ app: XCUIApplication) {
    let trace = app.descendants(matching: .any)["entry.debug.sourceTrace"].firstMatch
    for _ in 0..<3 where !trace.exists { app.swipeDown() }
    XCTAssertTrue(
      trace.waitForExistence(timeout: 5),
      "debug source trace must be present when -debug-source-trace is set")
    let rawTrace = (trace.value as? String) ?? ""
    let traceText = rawTrace.isEmpty ? trace.label : rawTrace
    XCTAssertTrue(
      traceText.contains("makeOverwritePreview"),
      "trace missing makeOverwritePreview: \(traceText)")
    XCTAssertTrue(traceText.contains("sourceLen=0"), "trace missing sourceLen=0: \(traceText)")
    XCTAssertTrue(traceText.contains("catLen=0"), "trace missing catLen=0: \(traceText)")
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
    let currentValue = (sourceAfter.value as? String) ?? ""
    let sourcePlaceholder = sourceAfter.placeholderValue ?? "Import source (optional)"
    XCTAssertTrue(
      currentValue.isEmpty || currentValue == sourcePlaceholder,
      "Source should remain empty after dismiss/navigate, got: \(currentValue)")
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
    let currentValue = (note.value as? String) ?? ""
    XCTAssertTrue(
      currentValue.isEmpty || currentValue == "Note",
      "Expected empty/placeholder, got: \(currentValue)")
  }
}
