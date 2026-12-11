import XCTest
import Vision

@MainActor
final class SyntheticManualEntryUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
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
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.direction"].value as? String, "Confirmed on acceptance")
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Selected")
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
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
    XCTAssertTrue(accept.isHittable, "Test acceptance should be available in the top toolbar")
    XCTAssertEqual(app.buttons.matching(identifier: "entry.save").count, 1)
    XCTAssertEqual(accept.label, "Accept test entry")
    XCTAssertLessThan(accept.frame.midY, app.frame.height * 0.2)
    XCTAssertTrue(app.buttons["entry.back"].isHittable)
    XCTAssertEqual(app.buttons["entry.back"].label, "Back to edit")
    XCTAssertTrue(app.staticTexts["This test stays in memory and does not save a real transaction."].exists)
    accept.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
  }

  func testIndependentReviewControls() {
    let app = XCUIApplication()
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.amount"].value as? String, "Confirmed on acceptance")
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.direction"].value as? String, "Selected")
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Selected")
  }

  func testIncompleteMeaningSavesDraftAndCannotCompleteUntilResolved() {
    let app = XCUIApplication()
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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
    XCTAssertTrue(app.descendants(matching: .any)["entry.review.amount"].label.contains("9223372036854775807"))
    let previewCapture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    previewCapture.name = "boundary-amount-preview"
    previewCapture.lifetime = .keepAlways
    add(previewCapture)
    app.buttons["entry.back"].tap()
    for _ in 0..<8 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "9223372036854775807")
    amount.tap()
    amount.typeText(XCUIKeyboardKey.delete.rawValue + "8")
    XCTAssertEqual(amount.value as? String, "9223372036854775808")
    app.buttons["Done"].firstMatch.tapIfPresent()
    scrollTo(app.buttons["entry.primaryAction"], app: app)
    app.buttons["entry.primaryAction"].tap()
    // overflow/malformed for completion; no completed record accepted
    XCTAssertFalse(app.staticTexts["Accepted in test memory"].exists)
  }

  func testRequiredAmountOptionalNoteAndDateEditor() {
    let app = XCUIApplication()
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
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

  private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
    for _ in 0..<8 where !element.isHittable { app.swipeUp() }
    XCTAssertTrue(element.isHittable)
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
              let box = try text.boundingBox(for: range)?.boundingBox else { continue }
        let rect = CGRect(x: screen.minX + box.minX * screen.width,
                          y: screen.minY + (1 - box.maxY) * screen.height,
                          width: box.width * screen.width, height: box.height * screen.height)
        if cellFrame.contains(rect) { return rect }
      }
      throw NSError(domain: "SyntheticAmountLayout", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Could not locate rendered \"\(needle)\" inside \(cell.frame)"])
    }
    let label = try visibleBox(for: "Amount")
    let value = try visibleBox(for: "120000")
    let fieldFrame = field.frame.insetBy(dx: -3, dy: -3)
    XCTAssertTrue(cellFrame.contains(field.frame), "The editable field must remain inside its form cell")
    XCTAssertTrue(fieldFrame.contains(value), "The full entered value must be visible inside its text field")
    XCTAssertLessThanOrEqual(label.maxX, field.frame.minX + 3, "The label must not overlap the editable field")
    XCTAssertLessThan(label.maxX, value.minX, "The label and displayed amount must not overlap")
    let overlap = min(label.maxY, value.maxY) - max(label.minY, value.minY)
    XCTAssertGreaterThan(overlap, min(label.height, value.height) * 0.4,
                         "The label and displayed amount must occupy the same row")
    print("Synthetic amount geometry: cell=\(cell.frame), field=\(field.frame), label=\(label), value=\(value)")
  }
}

private extension XCUIElement {
  func tapIfPresent() {
    if exists && isHittable { tap() }
  }
}
