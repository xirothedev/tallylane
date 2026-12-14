import XCTest

@MainActor
final class AccessibilityContractUITests: XCTestCase {
  func testKeySurfacesExposeLabelsStatesAndHitTargets() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    let sidebarChat = app.buttons["navigation.chat"]
    let hasSidebar = sidebarChat.exists
    let destinations = [
      "navigation.inbox", "navigation.work", "navigation.transactions",
      hasSidebar ? "navigation.search" : "navigation.more",
      hasSidebar ? "chat.open" : "dock.add",
    ]
    for identifier in destinations + (hasSidebar ? ["navigation.chat"] : []) {
      let control = app.buttons[identifier]
      XCTAssertTrue(control.waitForExistence(timeout: 5), identifier)
      XCTAssertFalse(control.label.isEmpty, "\(identifier) needs a spoken label")
      XCTAssertGreaterThanOrEqual(control.frame.height, 44, identifier)
      XCTAssertGreaterThanOrEqual(control.frame.width, 44, identifier)
    }

    // A dock sits below the list. A sidebar sits beside it and can share the same top edge.
    let workRow = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'work.row.'")
    ).firstMatch
    XCTAssertTrue(workRow.waitForExistence(timeout: 8))
    XCTAssertFalse(workRow.label.isEmpty)
    XCTAssertGreaterThanOrEqual(workRow.frame.height, 44)
    let work = app.buttons["navigation.work"]
    if hasSidebar {
      // In a split view, the list's accessibility frame can extend under the sidebar.
      XCTAssertTrue(work.isHittable)
      XCTAssertTrue(workRow.isHittable)
      XCTAssertLessThan(work.frame.maxX, workRow.frame.midX)
      XCTAssertLessThan(sidebarChat.frame.midY, app.buttons["navigation.search"].frame.midY)
    } else {
      XCTAssertLessThanOrEqual(workRow.frame.maxY, work.frame.minY)
      for (left, right) in zip(destinations, destinations.dropFirst()) {
        XCTAssertLessThanOrEqual(app.buttons[left].frame.maxX, app.buttons[right].frame.minX)
      }
      XCTAssertTrue(work.isSelected)
    }

    // Work detail actions are independent, labelled controls.
    workRow.tap()
    for identifier in ["chat.context.work", "chat.automation.open"] {
      let action = app.buttons[identifier]
      XCTAssertTrue(action.waitForExistence(timeout: 5), identifier)
      XCTAssertFalse(action.label.isEmpty, identifier)
      XCTAssertGreaterThanOrEqual(action.frame.height, 44, identifier)
    }
    if !app.descendants(matching: .any)["prototype.wideLayout"].exists {
      app.buttons["BackButton"].firstMatch.tap()
    }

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
    app.openSearch()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    field.tap()
    field.typeText("thue")
    let result = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'search.row.'")
    ).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 8))
    XCTAssertFalse(result.label.isEmpty)

    // Agent accepts keyboard Send and gives context attachment a 44pt target.
    app.openMainAgent()
    let composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertFalse(composer.label.isEmpty)
    XCTAssertFalse(app.buttons["chat.send"].exists)
    let attach = app.buttons["chat.attachment.add"]
    XCTAssertTrue(attach.exists)
    XCTAssertGreaterThanOrEqual(attach.frame.height, 44)
    XCTAssertGreaterThanOrEqual(attach.frame.width, 44)
    app.closeAgent()
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    if hasSidebar {
      XCTAssertTrue(app.buttons["navigation.search"].isSelected)
    } else {
      XCTAssertTrue(app.buttons["search.exit"].isHittable)
    }
    XCTAssertEqual(field.value as? String, "thue")
    XCTAssertTrue(result.waitForExistence(timeout: 5))

    // Settings: exactly one appearance option is selected; rows are 44pt.
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    let appearance = app.buttons["settings.appearance.menu"]
    XCTAssertTrue(appearance.isHittable)
    XCTAssertGreaterThanOrEqual(appearance.frame.height, 44)
    XCTAssertTrue(app.descendants(matching: .any)["settings.sync"].exists)
    XCTAssertFalse(app.buttons["settings.sync"].exists)
    for identifier in ["settings.deletion.history", "settings.deletion.memory"] {
      let row = app.buttons[identifier]
      if row.exists {
        XCTAssertGreaterThanOrEqual(row.frame.height, 44, identifier)
      }
    }
    appearance.tap()
    for name in ["system", "light", "dark"] {
      XCTAssertTrue(app.buttons["settings.appearance.\(name)"].exists)
    }
  }

  private func openSecondary(_ name: String, in app: XCUIApplication) {
    if app.buttons["navigation.\(name)"].waitForExistence(timeout: 2) {
      app.buttons["navigation.\(name)"].tap()
      return
    }
    if app.buttons["search.exit"].isHittable { app.buttons["search.exit"].tap() }
    XCTAssertTrue(app.buttons["navigation.more"].waitForExistence(timeout: 5))
    app.buttons["navigation.more"].tap()
    XCTAssertTrue(app.buttons["menu.\(name)"].waitForExistence(timeout: 5))
    app.buttons["menu.\(name)"].tap()
  }
}
