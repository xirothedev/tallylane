import UIKit
import XCTest

@MainActor
final class QAScreenshotTests: XCTestCase {
  private var variant: String {
    ProcessInfo.processInfo.environment["QA_VARIANT"] ?? "dark"
  }
  private var outputDirectory: String { "/tmp/tallylane-qa-capture/\(variant)" }
  private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
  private var orientation: String {
    ProcessInfo.processInfo.environment["QA_ORIENTATION"] ?? (isPad ? "landscape" : "portrait")
  }
  private func applyOrientation() {
    switch orientation {
    case "portrait": XCUIDevice.shared.orientation = .portrait
    case "landscapeRight": XCUIDevice.shared.orientation = .landscapeRight
    case "portraitUpsideDown": XCUIDevice.shared.orientation = .portraitUpsideDown
    default: XCUIDevice.shared.orientation = .landscapeLeft
    }
  }

  func testCapturePages() throws {
    let fileManager = FileManager.default
    try fileManager.createDirectory(
      atPath: outputDirectory, withIntermediateDirectories: true)
    let app = XCUIApplication()
    var launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", ProcessInfo.processInfo.environment["QA_APPEARANCE"] ?? "dark",
      "-prototype-scenario", "samples",
    ]
    if let contentSize = ProcessInfo.processInfo.environment["QA_CONTENT_SIZE"] {
      launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
    }
    app.launchArguments = launchArguments
    app.launch()
    applyOrientation()

    XCTAssertTrue(app.buttons["navigation.work"].waitForExistence(timeout: 15))
    save("work", from: app)

    let workRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.'"))
    let workRow = isPad && workRows.count > 1 ? workRows.element(boundBy: 1) : workRows.firstMatch
    XCTAssertTrue(workRow.waitForExistence(timeout: 8))
    workRow.tap()
    let workDetail = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH 'work.detail.'")).firstMatch
    XCTAssertTrue(workDetail.waitForExistence(timeout: 8))
    save("work-detail", from: app)
    if !isPad { goBack(in: app) }

    XCTAssertTrue(tapIdentifier("navigation.inbox", in: app))
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    save("inbox", from: app)
    let inboxRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inbox.row.'"))
    let inboxRow =
      isPad && inboxRows.count > 1 ? inboxRows.element(boundBy: 1) : inboxRows.firstMatch
    XCTAssertTrue(inboxRow.waitForExistence(timeout: 8))
    inboxRow.tap()
    let inboxDetail = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH 'inbox.detail.'")).firstMatch
    XCTAssertTrue(inboxDetail.waitForExistence(timeout: 8))
    save("inbox-detail", from: app)
    if !isPad { goBack(in: app) }

    if !tapIdentifier("chat.open", in: app) {
      _ = tapIdentifier("navigation.chat", in: app)
    }
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForExistence(timeout: 8))
    save("chat", from: app)
    if app.buttons["chat.close"].exists {
      app.buttons["chat.close"].tap()
    }

    _ = tapIdentifier("navigation.search", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 8))
    save("search", from: app)

    openSecondary("transactions", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["transactions.content"].waitForExistence(timeout: 8))
    save("transactions", from: app)
    openSecondary("sync", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["sync.content"].waitForExistence(timeout: 8))
    save("sync", from: app)
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    save("settings", from: app)
  }

  func testSearchOpensMatchingWorkAndTransaction() throws {
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    XCTAssertTrue(app.buttons["navigation.search"].waitForExistence(timeout: 15))
    app.buttons["navigation.search"].tap()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(field.isHittable)
    field.tap()
    field.typeText("thue")

    let work = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.row.work.'"))
      .firstMatch
    XCTAssertTrue(work.waitForExistence(timeout: 8))
    let workID = work.identifier.replacingOccurrences(of: "search.row.work.", with: "")
    work.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["work.detail.\(workID)"].waitForExistence(timeout: 8),
      "Opened Work detail should match the searched row")
    if app.buttons["search.detail.close"].exists {
      app.buttons["search.detail.close"].tap()
    }
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(
      (field.value as? String)?.hasPrefix("thue") == true,
      "Search query should survive opening Work, got \(String(describing: field.value))")

    let transaction = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'search.row.transaction.'")
    ).firstMatch
    XCTAssertTrue(transaction.waitForExistence(timeout: 8))
    let sourceID = transaction.identifier.replacingOccurrences(
      of: "search.row.transaction.", with: "")
    transaction.tap()
    XCTAssertTrue(app.descendants(matching: .any)["source.detail"].waitForExistence(timeout: 8))
    XCTAssertTrue(
      app.staticTexts["source.detail.title.\(sourceID)"].waitForExistence(timeout: 8),
      "Opened transaction detail should match the searched row")
    app.buttons["source.close"].tap()
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(
      (field.value as? String)?.hasPrefix("thue") == true,
      "Search query should survive opening a transaction, got \(String(describing: field.value))")
  }

  func testAccessibilityAuditMainPages() throws {
    let app = XCUIApplication()
    var launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", ProcessInfo.processInfo.environment["QA_APPEARANCE"] ?? "dark",
      "-prototype-scenario", "samples",
    ]
    if let contentSize = ProcessInfo.processInfo.environment["QA_CONTENT_SIZE"] {
      launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
    }
    app.launchArguments = launchArguments
    app.launch()
    applyOrientation()
    XCTAssertTrue(app.buttons["navigation.work"].waitForExistence(timeout: 15))

    let findings = AuditFindings()
    func audit(_ page: String) {
      do {
        try app.performAccessibilityAudit(for: [
          .contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait,
        ]) { issue in
          let element = issue.element
          let target =
            element.map {
              "\($0.elementType) id=\($0.identifier) label=\($0.label) frame=\($0.frame)"
            } ?? "no element"
          findings.append(
            "[\(page)] \(issue.compactDescription) :: \(issue.detailedDescription) :: \(target)")
          return true
        }
      } catch {
        findings.append("[\(page)] audit error: \(error)")
      }
    }

    audit("work")
    _ = tapIdentifier("navigation.inbox", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    audit("inbox")
    if !tapIdentifier("chat.open", in: app) {
      _ = tapIdentifier("navigation.chat", in: app)
    }
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForExistence(timeout: 8))
    audit("chat")
    if app.buttons["chat.close"].exists {
      app.buttons["chat.close"].tap()
    }
    _ = tapIdentifier("navigation.search", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 8))
    audit("search")
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    audit("settings")

    let summary = findings.all.joined(separator: "\n")
    print("ACCESSIBILITY FINDINGS:\n\(summary)")
    let attachment = XCTAttachment(string: summary)
    attachment.name = "accessibility-audit"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func openSecondary(_ name: String, in app: XCUIApplication) {
    if tapIdentifier("navigation.\(name)", in: app) { return }
    _ = tapIdentifier("navigation.more", in: app)
    _ = tapIdentifier("menu.\(name)", in: app)
  }

  @discardableResult
  private func tapIdentifier(_ identifier: String, in app: XCUIApplication) -> Bool {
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

  private func revealSidebar(in app: XCUIApplication) {
    let labels = ["Toggle Sidebar", "Thanh bên", "Sidebar"]
    for label in labels {
      let button = app.buttons[label]
      if button.exists, button.isHittable {
        button.tap()
        return
      }
    }
  }

  private func goBack(in app: XCUIApplication) {
    let back = app.navigationBars.buttons.element(boundBy: 0)
    if back.waitForExistence(timeout: 3) {
      back.tap()
    }
  }

  private func save(_ name: String, from app: XCUIApplication) {
    let url = URL(fileURLWithPath: outputDirectory).appendingPathComponent("\(name).png")
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
  }
}

private final class AuditFindings: @unchecked Sendable {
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
