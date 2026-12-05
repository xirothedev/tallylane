import XCTest

/// Captures the DEBUG-only, in-memory synthetic form for design review.
@MainActor
final class SyntheticManualEntryCaptureTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
  }

  func testVietnameseSyntheticEntryReviewScreenshots() {
    let app = XCUIApplication()
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()

    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Chỉ dành cho dữ liệu giả lập"].exists)
    amount.tap()
    amount.typeText("-120000")
    XCTAssertEqual(amount.value as? String, "-120000")
    XCTAssertEqual(amount.label, "Số tiền, bắt buộc")
    XCTAssertGreaterThan(amount.frame.minX, 60, "Amount field should start after the label")
    let returnKey = app.buttons["Done"].firstMatch
    if returnKey.exists && returnKey.isHittable { returnKey.tap() }
    XCTAssertEqual(amount.value as? String, "-120000")
    capture("01-iphone-vi-populated-amount")

    let preview = app.buttons["entry.preview"]
    scrollTo(preview, in: app)
    preview.tap()
    XCTAssertTrue(app.navigationBars["Xem trước"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.direction"].value as? String, "Xác nhận khi chấp nhận")
    XCTAssertEqual(app.descendants(matching: .any)["entry.review.meaning"].value as? String, "Cần xác nhận")
    capture("01b-iphone-vi-unresolved-preview")
    app.buttons["entry.back"].tap()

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
    scrollTo(preview, in: app)
    preview.tap()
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
    app.launchArguments = ["--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
                           "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launch()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    scrollTo(amount, in: app)
    amount.tap()
    amount.typeText("-9223372036854775807")
    XCTAssertEqual(amount.value as? String, "-9223372036854775807")
    capture("08a-iphone-vi-accessibility-amount")
    app.swipeUp()
    capture("08b-iphone-vi-accessibility-amount-scrolled")
    XCTAssertEqual(amount.value as? String, "-9223372036854775807")
    let returnKey = app.buttons["Done"].firstMatch
    if returnKey.exists && returnKey.isHittable { returnKey.tap() }
    let preview = app.buttons["entry.preview"]
    scrollTo(preview, in: app)
    preview.tap()
    let heading = app.staticTexts["entry.preview.heading"]
    XCTAssertTrue(heading.waitForExistence(timeout: 5))
    XCTAssertTrue(heading.isHittable)
    XCTAssertTrue(app.buttons["entry.back"].isHittable)
    XCTAssertTrue(app.buttons["entry.save"].isHittable)
    capture("08-iphone-vi-accessibility-preview")
    app.buttons["entry.back"].tap()
    for _ in 0..<12 where !amount.isHittable { app.swipeDown() }
    XCTAssertEqual(amount.value as? String, "-9223372036854775807")
  }

  private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<12 where !element.isHittable { app.swipeUp() }
    XCTAssertTrue(element.isHittable, "Element unavailable: \(element)")
  }

  private func capture(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
