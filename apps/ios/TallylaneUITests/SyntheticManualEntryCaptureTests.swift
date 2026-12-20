import XCTest

/// Captures the DEBUG-only, in-memory synthetic form for design review.
@MainActor
final class SyntheticManualEntryCaptureTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated {
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func testVietnameseSyntheticEntryReviewScreenshots() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()

    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Chỉ dành cho dữ liệu giả lập"].exists)
    amount.tap()
    amount.typeText("-120000")
    XCTAssertEqual(amount.value as? String, "-120.000")
    XCTAssertEqual(amount.label, "Số tiền, bắt buộc")
    XCTAssertGreaterThan(amount.frame.minX, 60, "Amount field should start after the label")
    let returnKey = app.buttons["Done"].firstMatch
    if returnKey.exists && returnKey.isHittable { returnKey.tap() }
    XCTAssertEqual(amount.value as? String, "-120.000")
    capture("01-iphone-vi-populated-amount")

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, in: app)
    // Incomplete (meaning unresolved): save draft.
    XCTAssertTrue(primary.label.contains("Lưu nháp") || primary.label.contains("Save draft"))
    primary.tap()
    XCTAssertTrue(app.staticTexts["entry.draft.saved"].waitForExistence(timeout: 5))
    capture("01b-iphone-vi-draft-saved")

    let direction = app.buttons["entry.direction"]
    for _ in 0..<12 where !direction.isHittable { app.swipeDown() }
    XCTAssertTrue(direction.isHittable)
    direction.tap()
    app.buttons["entry.direction.choice.outflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, in: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    capture("02-iphone-vi-selected-direction-and-meaning")

    let date = app.buttons["entry.date.edit"]
    scrollTo(date, in: app)
    app.swipeUp()
    capture("03-iphone-vi-date-and-note")
    scrollTo(primary, in: app)
    XCTAssertEqual(primary.label, "Xem trước bản thử")
    primary.tap()
    XCTAssertTrue(app.navigationBars["Xem trước"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.navigationBars["Xem trước"].staticTexts["Xem trước"].isHittable)
    XCTAssertTrue(app.staticTexts["Bản thử chỉ lưu trong bộ nhớ, không lưu giao dịch thật."].exists)
    capture("04-iphone-vi-preview-top")

    let accept = app.buttons["entry.save"]
    XCTAssertTrue(accept.isHittable)
    XCTAssertEqual(accept.label, "Chấp nhận bản thử")
    XCTAssertEqual(app.buttons["entry.back"].label, "Quay lại sửa")
    capture("05-iphone-vi-preview-toolbar")
    accept.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
    capture("07-iphone-vi-accepted-in-memory")
  }

  func testAccessibilitySizePreviewHeadingAndBack() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    scrollTo(amount, in: app)
    amount.tap()
    amount.typeText("-9.223.372.036.854.775.807")
    XCTAssertEqual(amount.value as? String, "-9.223.372.036.854.775.807")
    capture("08a-iphone-vi-accessibility-amount")
    app.swipeUp()
    capture("08b-iphone-vi-accessibility-amount-scrolled")
    XCTAssertEqual(amount.value as? String, "-9.223.372.036.854.775.807")
    let hideKeyboard = app.buttons["entry.keyboard.hide"]
    if app.keyboards.firstMatch.exists {
      XCTAssertTrue(hideKeyboard.waitForExistence(timeout: 5))
      hideKeyboard.tap()
      XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    }

    let direction = app.buttons["entry.direction"]
    scrollTo(direction, in: app)
    XCTAssertTrue(direction.isHittable)
    direction.tap()
    app.buttons["entry.direction.choice.outflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, in: app)
    meaning.tap()
    let expense = app.buttons["entry.meaning.choice.expense"]
    XCTAssertTrue(expense.waitForExistence(timeout: 5))
    expense.tap()

    let primary = app.buttons["entry.primaryAction"]
    scrollTo(primary, in: app)
    primary.tap()
    let heading = app.staticTexts["entry.preview.heading"]
    XCTAssertTrue(heading.waitForExistence(timeout: 5))
    XCTAssertTrue(heading.isHittable)
    let back = app.buttons["entry.back"]
    scrollTo(back, in: app)
    XCTAssertTrue(back.isHittable)
    let save = app.buttons["entry.save"]
    scrollTo(save, in: app)
    XCTAssertTrue(save.isHittable)
    capture("08-iphone-vi-accessibility-preview")
    scrollTo(back, in: app)
    back.tap()
    for _ in 0..<12 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "-9.223.372.036.854.775.807")
  }

  func testVietnameseDuplicateReviewScreenshots() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()

    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    amount.tap()
    amount.typeText("-120000")
    let done1 = app.buttons["Done"].firstMatch
    if done1.exists && done1.isHittable { done1.tap() }
    if app.keyboards.count > 0 { app.navigationBars.firstMatch.tap() }
    let direction = app.buttons["entry.direction"]
    scrollTo(direction, in: app)
    direction.tap()
    app.buttons["entry.direction.choice.outflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, in: app)
    meaning.tap()
    app.buttons["entry.meaning.choice.expense"].tap()
    let note = app.textFields["entry.note"]
    scrollTo(note, in: app)
    note.tap()
    note.typeText("Ghi chú A")
    let done2 = app.buttons["Done"].firstMatch
    if done2.exists && done2.isHittable { done2.tap() }
    if app.keyboards.count > 0 {
      let returnKey = app.keyboards.buttons["return"]
      if returnKey.exists { returnKey.tap() }
    }

    let primary = app.buttons["entry.primaryAction"]
    primary.tap()
    XCTAssertTrue(app.navigationBars["Xem trước"].waitForExistence(timeout: 5))
    app.buttons["entry.save"].tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))

    // Change optional value, same economic key => duplicate dialog.
    scrollTo(note, in: app)
    note.tap()
    note.typeText(" mới")
    let done3 = app.buttons["Done"].firstMatch
    if done3.exists && done3.isHittable { done3.tap() }
    scrollTo(primary, in: app)
    primary.tap()
    XCTAssertTrue(app.navigationBars["Rà soát trùng lặp"].waitForExistence(timeout: 5))
    capture("09-iphone-vi-duplicate-dialog")

    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, in: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Xem trước ghi đè"].waitForExistence(timeout: 5))
    capture("10-iphone-vi-overwrite-preview-top")
    app.swipeUp()
    capture("11-iphone-vi-overwrite-preview-bottom")
  }

  private func scrollTo(
    _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    if element.isHittable { return }
    if element.exists {
      for _ in 0..<4 where !element.isHittable { app.swipeUp() }
      if element.isHittable { return }
      for _ in 0..<8 where !element.isHittable { app.swipeDown() }
      if element.isHittable { return }
    }
    // Element not found or still not hittable: scan downward first (avoid jumping to top).
    for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    if element.isHittable { return }
    for _ in 0..<6 where !element.isHittable { app.swipeDown() }
    if !element.isHittable {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "scrollTo-fail-capture"
      shot.lifetime = .keepAlways
      add(shot)
    }
    XCTAssertTrue(element.isHittable, "Element unavailable: \(element)", file: file, line: line)
  }

  private func capture(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
