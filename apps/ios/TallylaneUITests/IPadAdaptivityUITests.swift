import XCTest

@MainActor
final class IPadAdaptivityUITests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated { XCUIDevice.shared.orientation = .landscapeLeft }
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
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))

    openChat(in: app)
    var composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    composer.tap()
    composer.typeText(draft)
    XCTAssertEqual(composer.value as? String, draft)

    // Wide (landscape three-column) -> narrow (portrait detail column).
    XCUIDevice.shared.orientation = .portrait
    composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertEqual(composer.value as? String, draft, "Draft lost when crossing to compact width")

    // Navigate away and back while narrow.
    app.buttons["navigation.work"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 10))
    openChat(in: app)
    composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertEqual(composer.value as? String, draft, "Draft lost after navigating away and back")

    // Narrow -> wide again.
    XCUIDevice.shared.orientation = .landscapeLeft
    composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 10))
    XCTAssertEqual(composer.value as? String, draft, "Draft lost when crossing back to wide width")
  }

  private func openChat(in app: XCUIApplication) {
    let sidebarChat = app.buttons["navigation.chat"]
    if sidebarChat.waitForExistence(timeout: 3), sidebarChat.isHittable {
      sidebarChat.tap()
      return
    }
    if app.buttons["chat.open"].exists {
      app.buttons["chat.open"].tap()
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
