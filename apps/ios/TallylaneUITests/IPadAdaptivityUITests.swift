import UIKit
import XCTest

@MainActor
final class IPadAdaptivityUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    try MainActor.assumeIsolated {
      guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad sidebar") }
      XCUIDevice.shared.orientation = .landscapeLeft
    }
  }

  func testSearchAndSettingsStayAtBottomOfSidebar() {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples", "-prototype-appearance", "dark",
    ]
    app.launch()

    let search = app.buttons["navigation.search"]
    let settings = app.buttons["navigation.settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 15))
    XCTAssertTrue(search.isHittable)
    XCTAssertTrue(settings.isHittable)
    XCTAssertLessThanOrEqual(search.frame.maxY, settings.frame.minY)
    XCTAssertGreaterThan(settings.frame.minY, app.frame.minY + app.frame.height * 0.75)

    search.tap()
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 10))
    XCTAssertTrue(search.isSelected)

    settings.tap()
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 10))
    XCTAssertTrue(settings.isSelected)
    XCTAssertLessThanOrEqual(search.frame.maxY, settings.frame.minY)

    let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    screenshot.name = "ipad-sidebar-search-and-settings"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  func testDocumentsLibraryOpensFromSidebar() {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-scenario", "empty",
    ]
    app.launch()
    let documents = app.descendants(matching: .any)["navigation.documents"].firstMatch
    XCTAssertTrue(documents.waitForExistence(timeout: 10))
    documents.tap()
    XCTAssertTrue(app.buttons["document.library.add"].waitForExistence(timeout: 8))
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = "ipad-documents-library"
    attachment.lifetime = .keepAlways
    add(attachment)

    app.buttons["document.library.add"].tap()
    let createDocument = app.buttons["document.library.create"]
    XCTAssertTrue(createDocument.waitForExistence(timeout: 8))
    createDocument.tap()
    let search = app.textFields["document.picker.search"]
    XCTAssertTrue(search.waitForExistence(timeout: 8))
    let popup = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    popup.name = "ipad-document-destination-popup"
    popup.lifetime = .keepAlways
    add(popup)
    app.buttons["document.picker.close"].tap()
    XCTAssertTrue(search.waitForNonExistence(timeout: 8))
  }

  func testChatDraftSurvivesWideCompactTransitions() {
    checkDraftSurvivesTransitions(accessibilityTextSize: false)
  }

  func testChatDraftSurvivesWideCompactTransitionsAtAccessibilityXXXL() {
    checkDraftSurvivesTransitions(accessibilityTextSize: true)
  }

  private func checkDraftSurvivesTransitions(accessibilityTextSize: Bool) {
    let draft = "unsent draft 42"
    let app = XCUIApplication()
    var launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    if accessibilityTextSize {
      launchArguments += [
        "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
      ]
    }
    app.launchArguments = launchArguments
    app.launch()
    if accessibilityTextSize {
      tapVisibleSidebarItem("navigation.work", in: app, scrollingDown: true)
    } else {
      app.openWork()
    }
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    openChat(in: app, accessibilityTextSize: accessibilityTextSize)
    var composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10), app.debugDescription)
    composer.tap()
    composer.typeText(draft)
    XCTAssertEqual(composer.value as? String, draft)

    // Wide (landscape three-column) -> narrow (portrait detail column).
    XCUIDevice.shared.orientation = .portrait
    composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertEqual(composer.value as? String, draft, "Draft lost when crossing to compact width")

    // Navigate away and back while narrow.
    if accessibilityTextSize {
      tapVisibleSidebarItem("navigation.work", in: app, scrollingDown: false)
    } else {
      app.buttons["navigation.work"].tap()
    }
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 10))
    openChat(in: app, accessibilityTextSize: accessibilityTextSize)
    composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertEqual(composer.value as? String, draft, "Draft lost after navigating away and back")

    // Narrow -> wide again.
    XCUIDevice.shared.orientation = .landscapeLeft
    composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertEqual(composer.value as? String, draft, "Draft lost when crossing back to wide width")
  }

  private func tapVisibleSidebarItem(
    _ identifier: String, in app: XCUIApplication, scrollingDown: Bool
  ) {
    let sidebar = app.collectionViews["Thanh bên"]
    let footer = app.buttons["navigation.search"]
    let item = sidebar.buttons[identifier]
    XCTAssertTrue(sidebar.waitForExistence(timeout: 5))
    XCTAssertTrue(footer.waitForExistence(timeout: 5))

    for _ in 0..<6 {
      let top = sidebar.frame.minY + 110
      let bottom = footer.frame.minY - 16
      // XCTest can report an offscreen row as hittable when the pinned footer covers it.
      if item.exists, item.frame.midY > top, item.frame.midY < bottom, item.isHittable {
        item.tap()
        return
      }

      let origin = sidebar.coordinate(withNormalizedOffset: .zero)
      let upper = origin.withOffset(
        CGVector(
          dx: sidebar.frame.midX - sidebar.frame.minX,
          dy: top - sidebar.frame.minY))
      let lower = origin.withOffset(
        CGVector(
          dx: sidebar.frame.midX - sidebar.frame.minX,
          dy: bottom - sidebar.frame.minY))
      let start = scrollingDown ? lower : upper
      let end = scrollingDown ? upper : lower
      start.press(forDuration: 0.05, thenDragTo: end)
    }

    XCTFail("Could not scroll the sidebar to \(identifier). \(app.debugDescription)")
  }

  private func openChat(in app: XCUIApplication, accessibilityTextSize: Bool) {
    if accessibilityTextSize {
      tapVisibleSidebarItem("navigation.chat", in: app, scrollingDown: true)
      return
    }
    let sidebarChat = app.buttons["navigation.chat"]
    if sidebarChat.waitForExistence(timeout: 3), sidebarChat.isHittable {
      sidebarChat.tap()
      return
    }
    if app.revealMainAgent().exists {
      app.openMainAgent()
      return
    }
    for label in ["Toggle Sidebar", "Thanh bên", "Sidebar"] {
      let toggle = app.buttons[label]
      if toggle.exists, toggle.isHittable {
        toggle.tap()
        break
      }
    }
    if sidebarChat.waitForExistence(timeout: 3) {
      sidebarChat.tap()
    } else {
      XCTFail("No chat entry point")
    }
  }
}
