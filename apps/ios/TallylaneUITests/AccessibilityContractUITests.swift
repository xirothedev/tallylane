import XCTest

@MainActor
final class AccessibilityContractUITests: XCTestCase {
  func assertNavigationControls(_ app: XCUIApplication, hasSidebar: Bool) {
    let destinations = [
      "navigation.overview", "navigation.transactions", "navigation.inbox", "navigation.work",
      "navigation.search", "chat.open", "dock.add",
    ]
    for identifier in destinations + (hasSidebar ? ["navigation.chat"] : []) {
      let control = app.buttons[identifier]
      XCTAssertTrue(control.waitForExistence(timeout: 5), identifier)
      XCTAssertFalse(control.label.isEmpty, "\(identifier) needs a spoken label")
      XCTAssertGreaterThanOrEqual(control.frame.width, 44, identifier)
      if !hasSidebar, ["navigation.search", "chat.open"].contains(identifier) { continue }
      XCTAssertGreaterThanOrEqual(control.frame.height, 44, identifier)
    }
    if !hasSidebar { assertTopBarTouchHeight(app) }
  }

  /// iOS reports 36 points for a button inside a top bar group, but takes touches around it.
  ///
  /// Tap at the edges of a 44 point target instead of trusting the reported frame.
  func assertTopBarTouchHeight(_ app: XCUIApplication) {
    for edge in [-21.0, 21.0] {
      app.buttons["navigation.search"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        .withOffset(CGVector(dx: 0, dy: edge)).tap()
      let exit = app.buttons["search.exit"]
      XCTAssertTrue(exit.waitForExistence(timeout: 5), "navigation.search at \(edge)")
      exit.tap()
      XCTAssertTrue(exit.waitForNonExistence(timeout: 5))
      app.buttons["chat.open"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        .withOffset(CGVector(dx: 0, dy: edge)).tap()
      XCTAssertTrue(
        app.descendants(matching: .any)["chat.composer"].waitForExistence(timeout: 5),
        "chat.open at \(edge)")
      app.closeAgent()
      XCTAssertTrue(app.buttons["navigation.search"].waitForExistence(timeout: 5))
    }
  }

  func assertWorkSurface(_ app: XCUIApplication, hasSidebar: Bool) {
    let workRow = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'work.row.'")
    ).firstMatch
    XCTAssertTrue(workRow.waitForExistence(timeout: 8))
    XCTAssertFalse(workRow.label.isEmpty)
    XCTAssertGreaterThanOrEqual(workRow.frame.height, 44)
    let work = app.buttons["navigation.work"]
    let sidebarChat = app.buttons["navigation.chat"]
    if hasSidebar {
      XCTAssertTrue(work.isHittable)
      XCTAssertTrue(workRow.isHittable)
      XCTAssertLessThan(work.frame.maxX, workRow.frame.midX)
      XCTAssertLessThan(sidebarChat.frame.midY, app.buttons["navigation.search"].frame.midY)
    } else {
      XCTAssertLessThanOrEqual(workRow.frame.maxY, work.frame.minY)
      let destinations = [
        "navigation.overview", "navigation.transactions", "navigation.inbox", "navigation.work",
        "dock.add",
      ]
      for (left, right) in zip(destinations, destinations.dropFirst()) {
        XCTAssertLessThanOrEqual(app.buttons[left].frame.maxX, app.buttons[right].frame.minX)
      }
      XCTAssertTrue(work.isSelected)
    }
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
  }

  func assertInboxAndSearch(_ app: XCUIApplication) -> (field: XCUIElement, result: XCUIElement) {
    app.buttons["navigation.inbox"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    let inboxRow = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'inbox.row.'")
    ).firstMatch
    XCTAssertTrue(inboxRow.waitForExistence(timeout: 8))
    XCTAssertFalse(inboxRow.label.isEmpty)
    XCTAssertFalse((inboxRow.value as? String ?? "").isEmpty, "Inbox row should expose read state")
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
    return (field, result)
  }

  func assertAgentAndSettings(
    _ app: XCUIApplication, hasSidebar: Bool, field: XCUIElement, result: XCUIElement
  ) {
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
    app.openSettings()
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    let appearance = app.buttons["settings.appearance.menu"]
    XCTAssertTrue(appearance.isHittable)
    XCTAssertGreaterThanOrEqual(appearance.frame.height, 44)
    // Sync has no destination of its own: Settings is the way to it.
    let sync = app.buttons["settings.sync"]
    XCTAssertTrue(sync.exists)
    XCTAssertFalse(sync.label.isEmpty)
    XCTAssertGreaterThanOrEqual(sync.frame.height, 44)
    XCTAssertFalse(app.buttons["navigation.sync"].exists)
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
}
