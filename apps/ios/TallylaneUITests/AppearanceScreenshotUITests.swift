import XCTest

@MainActor
final class AppearanceScreenshotUITests: XCTestCase {
  func testMainSurfacesInLightAndDark() {
    continueAfterFailure = false
    for appearance in ["light", "dark"] {
      captureSurfaces(appearance: appearance)
    }
  }

  private func captureSurfaces(appearance: String) {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", appearance, "-prototype-scenario", "samples",
    ]
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 10))
    capture("work-\(appearance)", app: app)
    app.openMainAgent()
    XCTAssertTrue(app.descendants(matching: .any)["chat.welcome"].waitForExistence(timeout: 10))
    capture("chat-\(appearance)", app: app)
    if app.buttons["chat.close"].exists {
      app.buttons["chat.close"].tap()
    }
    if app.buttons["navigation.more"].waitForExistence(timeout: 3) {
      app.buttons["navigation.more"].tap()
      app.buttons["menu.documents"].tap()
    } else {
      let documents = app.descendants(matching: .any)["navigation.documents"].firstMatch
      XCTAssertTrue(documents.waitForExistence(timeout: 8))
      documents.tap()
    }
    XCTAssertTrue(app.buttons["document.library.add"].waitForExistence(timeout: 8))
    capture("artifacts-\(appearance)", app: app)
  }

  private func capture(_ name: String, app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
