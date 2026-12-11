import XCTest

@MainActor
final class AccessibilityContractUITests: XCTestCase {
  func testKeySurfacesExposeLabelsStatesAndHitTargets() throws {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    // Shell dock: every control is labelled and meets the 44pt target.
    for identifier in ["navigation.work", "navigation.inbox", "chat.open", "navigation.search"] {
      let control = app.buttons[identifier]
      XCTAssertTrue(control.waitForExistence(timeout: 5), identifier)
      XCTAssertFalse(control.label.isEmpty, "\(identifier) needs a spoken label")
      XCTAssertGreaterThanOrEqual(control.frame.height, 44, identifier)
      XCTAssertGreaterThanOrEqual(control.frame.width, 44, identifier)
    }

    // Work rows: labelled buttons, content ordered above the dock.
    let workRow = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'work.row.'")
    ).firstMatch
    XCTAssertTrue(workRow.waitForExistence(timeout: 8))
    XCTAssertFalse(workRow.label.isEmpty)
    XCTAssertGreaterThanOrEqual(workRow.frame.height, 44)
    XCTAssertLessThan(workRow.frame.minY, app.buttons["navigation.work"].frame.minY)

    // Work detail actions are independent, labelled controls.
    workRow.tap()
    for identifier in ["chat.context.work", "chat.automation.open"] {
      let action = app.buttons[identifier]
      if action.waitForExistence(timeout: 5) {
        XCTAssertFalse(action.label.isEmpty, identifier)
        XCTAssertGreaterThanOrEqual(action.frame.height, 44, identifier)
      }
    }
    app.buttons["BackButton"].firstMatch.tap()

    // Inbox rows expose read/unread state through their value.
    app.buttons["navigation.inbox"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    let inboxRow = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'inbox.row.'")
    ).firstMatch
    XCTAssertTrue(inboxRow.waitForExistence(timeout: 8))
    XCTAssertFalse(inboxRow.label.isEmpty)
    XCTAssertFalse((inboxRow.value as? String ?? "").isEmpty, "Inbox row should expose read state")

    // Search field is labelled and its results are actionable buttons.
    app.buttons["navigation.search"].tap()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    field.tap()
    field.typeText("thue")
    let result = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'search.row.'")
    ).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 8))
    XCTAssertFalse(result.label.isEmpty)

    // Chat composer: labelled, send target is 44pt and disabled while empty.
    app.buttons["chat.open"].tap()
    let composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertFalse(composer.label.isEmpty)
    let send = app.buttons["chat.send"]
    XCTAssertTrue(send.exists)
    XCTAssertGreaterThanOrEqual(send.frame.height, 44)
    XCTAssertGreaterThanOrEqual(send.frame.width, 44)
    XCTAssertFalse(send.isEnabled, "Send should stay disabled with an empty composer")
    app.buttons["chat.close"].tap()

    // Settings: exactly one appearance option is selected; rows are 44pt.
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    let appearance = ["system", "light", "dark"]
      .map { app.buttons["settings.appearance.\($0)"] }
      .filter(\.exists)
    XCTAssertEqual(appearance.filter(\.isSelected).count, 1)
    for identifier in ["settings.deletion.history", "settings.deletion.memory"] {
      let row = app.buttons[identifier]
      if row.exists {
        XCTAssertGreaterThanOrEqual(row.frame.height, 44, identifier)
      }
    }
  }

  private func openSecondary(_ name: String, in app: XCUIApplication) {
    if app.buttons["navigation.\(name)"].waitForExistence(timeout: 2) {
      app.buttons["navigation.\(name)"].tap()
      return
    }
    XCTAssertTrue(app.buttons["navigation.more"].waitForExistence(timeout: 5))
    app.buttons["navigation.more"].tap()
    XCTAssertTrue(app.buttons["menu.\(name)"].waitForExistence(timeout: 5))
    app.buttons["menu.\(name)"].tap()
  }
}
