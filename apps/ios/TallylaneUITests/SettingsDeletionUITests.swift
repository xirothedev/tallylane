import XCTest

@MainActor
final class SettingsDeletionUITests: XCTestCase {
  func testDeletionChoicesOnlyShowUnavailableDialog() throws {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    openSettings(in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))

    for identifier in ["settings.deletion.history", "settings.deletion.memory"] {
      let row = app.buttons[identifier]
      if !row.isHittable {
        app.descendants(matching: .any)["settings.content"].swipeUp()
      }
      XCTAssertTrue(row.waitForExistence(timeout: 5), identifier)
      row.tap()

      let dialog = app.sheets.firstMatch
      XCTAssertTrue(dialog.waitForExistence(timeout: 5), "No dialog for \(identifier)")
      XCTAssertTrue(dialog.staticTexts["Không thể xóa trong bản mẫu"].exists)
      XCTAssertTrue(
        dialog.staticTexts[
          "Bản mẫu tổng hợp này chỉ giữ dữ liệu trong phiên hiện tại; không có tài khoản, giao dịch hay bộ nhớ nào bị xóa."
        ].exists)
      // No destructive action is offered at all.
      XCTAssertEqual(dialog.buttons.count, 0)
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap()
      XCTAssertFalse(dialog.waitForExistence(timeout: 3))
    }

    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].exists)

    // Session data is untouched: Work still lists its rows after both dialogs.
    app.buttons["navigation.work"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 8))
    XCTAssertGreaterThan(
      app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.'")).count, 0)
  }

  private func openSettings(in app: XCUIApplication) {
    if app.buttons["navigation.settings"].waitForExistence(timeout: 2) {
      app.buttons["navigation.settings"].tap()
      return
    }
    XCTAssertTrue(app.buttons["navigation.more"].waitForExistence(timeout: 5))
    app.buttons["navigation.more"].tap()
    XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 5))
    app.buttons["menu.settings"].tap()
  }
}
