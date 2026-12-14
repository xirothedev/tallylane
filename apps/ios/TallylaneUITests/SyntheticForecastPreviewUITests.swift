import XCTest

@MainActor
final class SyntheticForecastPreviewUITests: XCTestCase {
  private func configureDevice() {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
  }

  func testVietnameseLandingShowsPartialTotalAndEvidence() {
    configureDevice()
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-forecast-landing", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()
    XCTAssertTrue(app.navigationBars["Dự báo mẫu"].waitForExistence(timeout: 10))
    let amount = app.descendants(matching: .any)["forecast.landing.amount"]
    assertDigits(amount, expected: "8500000")
    XCTAssertTrue(app.staticTexts["Dữ liệu minh họa · Chưa gồm phí gửi xe"].exists)
    let sources = app.buttons["Căn cứ từng khoản"]
    scrollTo(sources, app: app)
    sources.tap()
    let rentSource = app.staticTexts["Hợp đồng thuê mẫu xác nhận số tiền phải trả vào ngày 25."]
    scrollTo(rentSource, app: app)
  }

  func testNormalLaunchDoesNotExposeTheSyntheticForecast() {
    configureDevice()
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["forecast.synthetic.toggle"].exists)
    XCTAssertFalse(app.navigationBars["Test forecast"].exists)
  }

  func testEnglishShowsIncompleteThenSampleTotalAndSource() {
    configureDevice()
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-forecast", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    XCTAssertTrue(app.navigationBars["Test forecast"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Not enough data for a forecast"].exists)
    let actual = app.descendants(matching: .any)["forecast.actual.value"]
    XCTAssertTrue(actual.exists)
    assertDigits(actual, expected: "400000")
    XCTAssertFalse(app.descendants(matching: .any)["forecast.total.value"].exists)
    XCTAssertFalse(app.descendants(matching: .any)["forecast.remaining.value"].exists)
    let toggle = app.buttons["forecast.synthetic.toggle"]
    scrollTo(toggle, app: app)
    toggle.tap()
    let total = app.descendants(matching: .any)["forecast.total.value"]
    let remaining = app.descendants(matching: .any)["forecast.remaining.value"]
    XCTAssertTrue(total.waitForExistence(timeout: 5))
    XCTAssertTrue(remaining.exists)
    assertDigits(remaining, expected: "600000")
    assertDigits(total, expected: "1000000")
    XCTAssertFalse(app.staticTexts["Not enough data for a forecast"].exists)
    let estimate = app.buttons["forecast.source.estimate"]
    scrollTo(estimate, app: app)
    estimate.tap()
    XCTAssertTrue(app.navigationBars["Synthetic estimate"].waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.staticTexts["Sample estimate before deducting the payment; this is not a real bill."]
        .exists)
    app.navigationBars["Synthetic estimate"].buttons.firstMatch.tap()
    scrollTo(toggle, app: app)
    toggle.tap()
    let incomplete = app.staticTexts["Not enough data for a forecast"]
    scrollTo(incomplete, app: app, reverse: true)
    XCTAssertFalse(total.exists)
  }

  func testChangingTimeZoneRecalculatesAndReports() {
    configureDevice()
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-forecast", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    XCTAssertTrue(app.navigationBars["Test forecast"].waitForExistence(timeout: 10))
    let picker = app.descendants(matching: .any)["forecast.timezone"]
    scrollTo(picker, app: app)
    picker.tap()
    let utc = app.cells.buttons["UTC"]
    XCTAssertTrue(utc.waitForExistence(timeout: 5))
    utc.tap()
    let notice = app.staticTexts["forecast.recalculation.notice"]
    scrollTo(notice, app: app)
    XCTAssertTrue(
      app.staticTexts["The period or figures changed; see the new values below."].exists)
    XCTAssertFalse(app.staticTexts["The period and figures are unchanged."].exists)
  }

  func testVietnameseIncompleteAtAccessibilityTextSize() {
    configureDevice()
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-forecast", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]
    app.launch()
    XCTAssertTrue(app.navigationBars["Dự báo thử"].waitForExistence(timeout: 10))
    let timeZone = app.descendants(matching: .any)["forecast.timezone"]
    scrollTo(timeZone, app: app)
    XCTAssertTrue(timeZone.label.contains("Múi giờ dự báo"))
    XCTAssertFalse(app.staticTexts["Múi giờ của thiết bị"].exists)
    let incomplete = app.staticTexts["Chưa đủ dữ liệu để dự báo"]
    scrollTo(incomplete, app: app)
    XCTAssertFalse(app.descendants(matching: .any)["forecast.total.value"].exists)
    let toggle = app.buttons["forecast.synthetic.toggle"]
    scrollTo(toggle, app: app)
    toggle.tap()
    let total = app.descendants(matching: .any)["forecast.total.value"]
    scrollTo(total, app: app, reverse: true)
  }

  func testVietnameseLandingShowsPartialTotalAndEvidence() {
    configureDevice()
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-forecast-landing", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()
    XCTAssertTrue(app.navigationBars["Dự báo mẫu"].waitForExistence(timeout: 10))
    let amount = app.descendants(matching: .any)["forecast.landing.amount"]
    assertDigits(amount, expected: "8500000")
    XCTAssertTrue(app.staticTexts["Dữ liệu minh họa · Chưa gồm phí gửi xe"].exists)
    let sources = app.buttons["Căn cứ từng khoản"]
    scrollTo(sources, app: app)
    sources.tap()
    let rentSource = app.staticTexts["Hợp đồng thuê mẫu xác nhận số tiền phải trả vào ngày 25."]
    scrollTo(rentSource, app: app)
  }

  private func scrollTo(_ element: XCUIElement, app: XCUIApplication, reverse: Bool = false) {
    for _ in 0..<8 where !element.isHittable {
      if reverse { app.swipeDown() } else { app.swipeUp() }
    }
    XCTAssertTrue(element.waitForExistence(timeout: 5))
    XCTAssertTrue(element.isHittable)
  }

  private func assertDigits(_ element: XCUIElement, expected: String) {
    let candidates = [element.label, element.value as? String ?? ""]
    XCTAssertTrue(
      candidates.contains { String($0.filter(\.isNumber)) == expected }, "\(candidates)")
  }
}
