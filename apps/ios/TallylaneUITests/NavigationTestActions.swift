import XCTest

@MainActor
extension XCUIApplication {
  /// The Agent button in the top bar.
  func revealMainAgent() -> XCUIElement { buttons["chat.open"] }

  func openMainAgent() {
    let action = revealMainAgent()
    XCTAssertTrue(action.waitForExistence(timeout: 10))
    action.tap()
  }

  /// The app opens on Overview, so tests about Work go there first.
  func openWork() {
    let work = buttons["navigation.work"]
    XCTAssertTrue(work.waitForExistence(timeout: 15))
    work.tap()
  }

  /// Settings sit in the sidebar on iPad and behind the profile button on Overview on iPhone.
  func openSettings() {
    let settings = buttons["navigation.settings"]
    if !settings.waitForExistence(timeout: 2) {
      let exit = buttons["search.exit"]
      if exit.exists, exit.isHittable { exit.tap() }
      let overview = buttons["navigation.overview"]
      XCTAssertTrue(overview.waitForExistence(timeout: 5))
      overview.tap()
    }
    XCTAssertTrue(settings.waitForExistence(timeout: 5))
    settings.tap()
  }

  /// Documents sit in the sidebar on iPad and at the top of Work on iPhone.
  func openDocuments() {
    let documents = buttons["navigation.documents"]
    if !documents.waitForExistence(timeout: 2) { openWork() }
    XCTAssertTrue(documents.waitForExistence(timeout: 5))
    documents.tap()
  }

  func openSearch() {
    let search = buttons["navigation.search"]
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    search.tap()
  }

  func closeAgent() {
    let close = buttons["chat.close"]
    if close.exists && close.isHittable {
      close.tap()
    } else {
      dismissTopSheet()
    }
  }

  func dismissTopSheet() {
    let bars = navigationBars.allElementsBoundByIndex
    let bar =
      bars.last(where: { $0.exists && $0.isHittable }) ?? bars.last ?? navigationBars.firstMatch
    XCTAssertTrue(bar.exists)
    let handle = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28))
    let end = handle.withOffset(CGVector(dx: 0, dy: frame.height * 0.56))
    handle.press(forDuration: 0.1, thenDragTo: end)
  }

  func sendAgentDraft() {
    let composer = descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    composer.typeText("\n")
  }
}
