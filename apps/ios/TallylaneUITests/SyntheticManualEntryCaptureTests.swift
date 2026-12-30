import XCTest

/// Captures the DEBUG-only, in-memory synthetic form for design review.
@MainActor
final class SyntheticManualEntryCaptureTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated {
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func acceptVietnamesePreview(_ app: XCUIApplication) {
    let accept = app.buttons["entry.save"]
    XCTAssertTrue(accept.isHittable)
    XCTAssertEqual(accept.label, "Chấp nhận bản thử")
    XCTAssertEqual(app.buttons["entry.back"].label, "Quay lại sửa")
    capture("05-iphone-vi-preview-toolbar")
    accept.tap()
    XCTAssertTrue(app.staticTexts["entry.saved"].waitForExistence(timeout: 5))
    capture("07-iphone-vi-accepted-in-memory")
  }

  func captureOverwritePreview(_ app: XCUIApplication) {
    let overwrite = app.buttons["entry.duplicate.overwrite"]
    scrollTo(overwrite, in: app)
    overwrite.tap()
    XCTAssertTrue(app.navigationBars["Xem trước ghi đè"].waitForExistence(timeout: 5))
    capture("10-iphone-vi-overwrite-preview-top")
    app.swipeUp()
    capture("11-iphone-vi-overwrite-preview-bottom")
  }

  func scrollTo(
    _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    if element.isHittable { return }
    if element.exists {
      for _ in 0..<4 where !element.isHittable { app.swipeUp() }
      if element.isHittable { return }
      for _ in 0..<8 where !element.isHittable { app.swipeDown() }
      if element.isHittable { return }
    }
    // Element not found or still not hittable: scan downward first (avoid jumping to top).
    for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    if element.isHittable { return }
    for _ in 0..<6 where !element.isHittable { app.swipeDown() }
    if !element.isHittable {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "scrollTo-fail-capture"
      shot.lifetime = .keepAlways
      add(shot)
    }
    XCTAssertTrue(element.isHittable, "Element unavailable: \(element)", file: file, line: line)
  }

  func dismissCaptureKeyboard(_ app: XCUIApplication) {
    guard app.keyboards.firstMatch.exists else { return }
    let hide = app.buttons["entry.keyboard.hide"]
    if hide.waitForExistence(timeout: 2), hide.isHittable {
      hide.tap()
    } else if app.buttons["Done"].firstMatch.exists, app.buttons["Done"].firstMatch.isHittable {
      app.buttons["Done"].firstMatch.tap()
    }
    _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 2)
  }

  func capture(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
