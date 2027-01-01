import XCTest

@MainActor
final class OverviewUITests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = false }

  func testOverviewLeadsToItsDetails() throws {
    let app = launch(appearance: "light", extra: ["-prototype-scenario", "samples"])
    XCTAssertTrue(element("overview.content", in: app).waitForExistence(timeout: 10))
    capture("overview-light")

    element("overview.decision.suggestion-cash", in: app).tap()
    XCTAssertTrue(element("inbox.detail.suggestion-cash", in: app).waitForExistence(timeout: 5))
    app.navigationBars.buttons.firstMatch.tap()

    element("overview.spent", in: app).tap()
    XCTAssertTrue(app.navigationBars["Đã chi tháng này"].waitForExistence(timeout: 5))
    app.navigationBars.buttons.firstMatch.tap()

    let all = app.buttons["overview.recent.all"]
    for _ in 0..<5 where !all.isHittable { app.swipeUp() }
    capture("overview-light-scrolled")
    all.tap()
    XCTAssertTrue(element("transactions.content", in: app).waitForExistence(timeout: 5))
  }

  func testOverviewDark() {
    let app = launch(appearance: "dark")
    XCTAssertTrue(element("overview.content", in: app).waitForExistence(timeout: 10))
    capture("overview-dark")
  }

  func testOverviewAtAccessibilitySize() {
    let app = launch(
      appearance: "light",
      extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
    XCTAssertTrue(element("overview.content", in: app).waitForExistence(timeout: 10))
    capture("overview-large-text")
  }

  func testFirstRunOffersRecordingBeforeSepay() {
    let app = launch(
      appearance: "light", extra: ["-prototype-scenario", "empty"])
    let record = app.buttons["overview.empty.record"]
    let connect = app.buttons["overview.empty.connect"]
    XCTAssertTrue(record.waitForExistence(timeout: 10))
    XCTAssertTrue(connect.exists)
    XCTAssertLessThan(record.frame.minY, connect.frame.minY)
    capture("overview-empty")
  }

  /// Runs only against a local server with seeded, unreviewed transactions.
  func testConfirmingSyncedTransactionsFillsSpent() throws {
    let environment = ProcessInfo.processInfo.environment
    guard let url = environment["LIVE_SERVER_URL"], let token = environment["LIVE_SERVER_TOKEN"]
    else { throw XCTSkip("No local server supplied") }
    let app = launch(
      appearance: "light",
      server: [
        "TALLYLANE_SERVER_API_BASE_URL": url, "TALLYLANE_SERVER_TEST_ACCESS_TOKEN": token,
      ])
    let review = element("overview.review", in: app)
    XCTAssertTrue(review.waitForExistence(timeout: 20))
    capture("live-overview-before")
    review.tap()

    // Batch first: the newest rows are the only ones guaranteed to fall in the current month,
    // and "spent" counts expenses of this month only.
    XCTAssertTrue(app.buttons["review.select"].waitForExistence(timeout: 10))
    capture("live-review")
    app.buttons["review.select"].tap()
    let rows = app.cells
    var picked = 0
    for index in 0..<min(rows.count, 8) where picked < 3 {
      let row = rows.element(boundBy: index)
      guard row.isHittable else { continue }
      row.tap()
      picked = Int(app.buttons["review.markExpense"].label.filter(\.isNumber)) ?? 0
    }
    XCTAssertGreaterThan(picked, 0)
    capture("live-review-selected")
    app.buttons["review.markExpense"].tap()
    XCTAssertTrue(app.buttons["review.select"].waitForExistence(timeout: 10))

    let choose = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'review.choose.'")
    ).firstMatch
    XCTAssertTrue(choose.waitForExistence(timeout: 10))
    choose.tap()
    let single = app.buttons["Chuyển giữa tài khoản của bạn"]
    XCTAssertTrue(single.waitForExistence(timeout: 5))
    capture("live-review-menu")
    single.tap()

    app.navigationBars.buttons.element(boundBy: 0).tap()
    checkOverviewSources(in: app)
  }

  private func checkOverviewSources(in app: XCUIApplication) {
    XCTAssertTrue(element("overview.content", in: app).waitForExistence(timeout: 10))
    capture("live-overview-after")
    element("overview.spent", in: app).tap()
    let synced = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'overview.synced.'")
    ).firstMatch
    XCTAssertTrue(synced.waitForExistence(timeout: 10))
    capture("live-spent-sources")
    synced.tap()
    XCTAssertTrue(app.staticTexts["Đây là khoản gì?"].waitForExistence(timeout: 10))
    capture("live-detail")
    app.buttons["Đóng"].tap()

    app.buttons["navigation.transactions"].tap()
    XCTAssertTrue(element("transactions.review", in: app).waitForExistence(timeout: 20))
    capture("live-transactions")
  }

  private func launch(
    appearance: String, extra: [String] = [], server: [String: String] = [:]
  ) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment = server
    app.launchArguments =
      [
        "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
        "-prototype-appearance", appearance,
      ] + extra
    app.launch()
    return app
  }

  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  private func capture(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
