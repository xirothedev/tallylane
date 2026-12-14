import XCTest

@MainActor
final class SettingsDeletionUITests: XCTestCase {
  func testLanguageSwitchUpdatesTheAppAndSurvivesRelaunch() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launchEnvironment["TALLYLANE_TEST_LANGUAGE_SUITE"] = UUID().uuidString
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    openSettings(in: app)
    app.buttons["settings.language"].tap()
    XCTAssertTrue(app.navigationBars["Ngôn ngữ"].waitForExistence(timeout: 5))
    app.buttons["settings.language.en"].tap()
    XCTAssertTrue(app.navigationBars["Language"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.buttons["settings.language.system"].label, "System")

    app.terminate()
    app.launch()
    XCTAssertTrue(app.buttons["navigation.work"].waitForExistence(timeout: 15))
    XCTAssertEqual(app.buttons["navigation.work"].label, "Work")
    let rent = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(rent.waitForExistence(timeout: 5))
    XCTAssertTrue(rent.label.contains("Track rent spending"))

    app.openMainAgent()
    let composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    XCTAssertEqual(composer.label, "Type a sample message…")
    app.closeAgent()

    openSettings(in: app)
    app.buttons["settings.language"].tap()
    app.buttons["settings.language.vi"].tap()
    XCTAssertTrue(app.navigationBars["Ngôn ngữ"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.buttons["settings.language.system"].label, "Theo hệ thống")
  }

  func testPrivacyNoticeIsReachableFromSettings() {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    openSettings(in: app)
    let settings = app.descendants(matching: .any)["settings.content"]
    XCTAssertTrue(settings.waitForExistence(timeout: 8))
    let notice = app.buttons["settings.privacy.notice"]
    if !notice.isHittable { settings.swipeUp() }
    XCTAssertTrue(notice.waitForExistence(timeout: 5))
    notice.tap()

    XCTAssertTrue(app.navigationBars["Dữ liệu và quyền riêng tư"].waitForExistence(timeout: 5))
    XCTAssertTrue(
      app.staticTexts.containing(
        NSPredicate(format: "label CONTAINS %@", "Tallylane lưu trên thiết bị")
      ).firstMatch.exists)
  }

  func testMainHistoryRequiresConfirmationAndMemoryShowsUnavailable() throws {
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
      if identifier == "settings.deletion.history" {
        XCTAssertTrue(dialog.staticTexts["Xóa lịch sử Agent chính?"].exists)
        XCTAssertTrue(
          dialog.buttons.matching(identifier: "settings.history.clear").firstMatch.exists)
      } else {
        XCTAssertTrue(dialog.staticTexts["Không thể xóa trong bản mẫu"].exists)
        XCTAssertEqual(dialog.buttons.count, 0)
      }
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
