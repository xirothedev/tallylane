import XCTest

@MainActor
extension XCUIApplication {
  func revealMainAgent() -> XCUIElement {
    let action = buttons["chat.open"]
    let add = buttons["dock.add"]
    if !action.exists && add.exists && add.isHittable { add.tap() }
    return action
  }

  func openMainAgent() {
    let action = revealMainAgent()
    if !action.waitForExistence(timeout: 5) {
      let add = buttons["dock.add"]
      if add.exists {
        let bounds = add.frame
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        if !bounds.isEmpty, frame.contains(center), !action.exists {
          // The glass button can be visible before XCTest resolves its accessibility hit point.
          add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
      }
    }
    XCTAssertTrue(action.waitForExistence(timeout: 10))
    action.tap()
  }

  func openSearch() {
    let search = buttons["navigation.search"]
    if !search.exists || !search.isHittable { buttons["navigation.more"].tap() }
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
