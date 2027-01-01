import UIKit
import XCTest

extension QAScreenshotTests {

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
    auditMainPages(app, findings: findings)
    let summary = findings.all.joined(separator: "\n")
    print("ACCESSIBILITY FINDINGS:\n\(summary)")
    let attachment = XCTAttachment(string: summary)
    attachment.name = "accessibility-audit"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func auditPage(_ page: String, app: XCUIApplication, findings: AuditFindings) {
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

  func auditMainPages(_ app: XCUIApplication, findings: AuditFindings) {
    auditPage("overview", app: app, findings: findings)
    _ = tapIdentifier("navigation.transactions", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["transactions.content"].waitForExistence(timeout: 8))
    auditPage("transactions", app: app, findings: findings)
    app.openWork()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 8))
    auditPage("work", app: app, findings: findings)
    _ = tapIdentifier("navigation.inbox", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    auditPage("inbox", app: app, findings: findings)
    if isPad && !app.buttons["chat.open"].isHittable {
      _ = tapIdentifier("navigation.chat", in: app)
    } else {
      app.openMainAgent()
    }
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForExistence(timeout: 8))
    auditPage("chat", app: app, findings: findings)
    app.closeAgent()
    app.openSearch()
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 8))
    auditPage("search", app: app, findings: findings)
    if !isPad { app.buttons["search.exit"].tap() }
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    auditPage("settings", app: app, findings: findings)
  }
}
