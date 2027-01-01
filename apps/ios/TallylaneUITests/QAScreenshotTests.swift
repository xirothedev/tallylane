import UIKit
import XCTest

@MainActor
final class QAScreenshotTests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = false }

  var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
  var orientation: String {
    ProcessInfo.processInfo.environment["QA_ORIENTATION"] ?? (isPad ? "landscape" : "portrait")
  }

  func applyOrientation() {
    switch orientation {
    case "portrait": XCUIDevice.shared.orientation = .portrait
    case "landscapeRight": XCUIDevice.shared.orientation = .landscapeRight
    case "portraitUpsideDown": XCUIDevice.shared.orientation = .portraitUpsideDown
    default: XCUIDevice.shared.orientation = .landscapeLeft
    }
  }

  func openSecondary(_ name: String, in app: XCUIApplication) {
    switch name {
    case "settings": app.openSettings()
    case "sync":
      app.openSettings()
      XCTAssertTrue(tapIdentifier("settings.sync", in: app))
    default: XCTAssertTrue(tapIdentifier("navigation.\(name)", in: app), name)
    }
  }

  @discardableResult
  func tapIdentifier(_ identifier: String, in app: XCUIApplication) -> Bool {
    let button = app.buttons[identifier]
    if button.waitForExistence(timeout: 2), button.isHittable {
      button.tap()
      return true
    }
    revealSidebar(in: app)
    let any = app.descendants(matching: .any)[identifier]
    if any.waitForExistence(timeout: 4) {
      if any.isHittable {
        any.tap()
      } else {
        any.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
      }
      return true
    }
    return false
  }

  func revealSidebar(in app: XCUIApplication) {
    let labels = ["Toggle Sidebar", "Thanh bên", "Sidebar"]
    for label in labels {
      let button = app.buttons[label]
      if button.exists, button.isHittable {
        button.tap()
        return
      }
    }
  }

  func goBack(in app: XCUIApplication) {
    let back = app.buttons["BackButton"].firstMatch
    if back.waitForExistence(timeout: 3) {
      back.tap()
    }
  }

  func captureAttachment(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

final class AuditFindings: @unchecked Sendable {
  private let lock = NSLock()
  private var items: [String] = []

  func append(_ item: String) {
    lock.lock()
    defer { lock.unlock() }
    items.append(item)
  }

  var all: [String] {
    lock.lock()
    defer { lock.unlock() }
    return items
  }
}
