import UIKit
import XCTest

@MainActor
final class QAScreenshotTests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = false }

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

  func testCapturePages() {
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
    captureAttachment("work")

    let workRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.'"))
    let workRow = isPad && workRows.count > 1 ? workRows.element(boundBy: 1) : workRows.firstMatch
    XCTAssertTrue(workRow.waitForExistence(timeout: 8))
    workRow.tap()
    let workDetail = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH 'work.detail.'")).firstMatch
    XCTAssertTrue(workDetail.waitForExistence(timeout: 8))
    captureAttachment("work-detail")
    if !isPad { goBack(in: app) }

    XCTAssertTrue(tapIdentifier("navigation.inbox", in: app))
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    captureAttachment("inbox")
    let inboxRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inbox.row.'"))
    let inboxRow =
      isPad && inboxRows.count > 1 ? inboxRows.element(boundBy: 1) : inboxRows.firstMatch
    XCTAssertTrue(inboxRow.waitForExistence(timeout: 8))
    inboxRow.tap()
    let inboxDetail = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH 'inbox.detail.'")).firstMatch
    XCTAssertTrue(inboxDetail.waitForExistence(timeout: 8))
    captureAttachment("inbox-detail")
    if !isPad { goBack(in: app) }

    if isPad && !app.buttons["chat.open"].isHittable {
      _ = tapIdentifier("navigation.chat", in: app)
    } else {
      app.openMainAgent()
    }
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForExistence(timeout: 8))
    captureAttachment("agent")
    app.closeAgent()

    app.openSearch()
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 8))
    captureAttachment("search")
    if !isPad { app.buttons["search.exit"].tap() }

    openSecondary("transactions", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["transactions.content"].waitForExistence(timeout: 8))
    captureAttachment("transactions")
    openSecondary("sync", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["sync.content"].waitForExistence(timeout: 8))
    captureAttachment("sync")
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    captureAttachment("settings")
  }

  func testSearchOpensMatchingWorkAndTransaction() throws {
    XCUIDevice.shared.orientation = isPad ? .landscapeLeft : .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    if !isPad { app.buttons["navigation.inbox"].tap() }
    app.openSearch()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(field.isHittable)
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "Search should focus on entry")
    let searchPane = app.descendants(matching: .any)["search.content"]
    XCTAssertTrue(searchPane.exists)
    if !isPad {
      XCTAssertEqual(field.frame.midY, app.buttons["dock.add"].frame.midY, accuracy: 12)
    }
    field.tap()
    field.typeText("thue")

    let work = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.row.work.'"))
      .firstMatch
    XCTAssertTrue(work.waitForExistence(timeout: 8))
    if isPad {
      let resultsList = app.collectionViews["search.content"]
      XCTAssertTrue(resultsList.waitForExistence(timeout: 5))
      XCTAssertGreaterThan(resultsList.frame.width, app.frame.width * 0.55)
    }
    captureAttachment(isPad ? "ipad-search-typing" : "iphone-search-typing")
    let workID = work.identifier.replacingOccurrences(of: "search.row.work.", with: "")
    work.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["work.detail.\(workID)"].waitForExistence(timeout: 8),
      "Opened Work detail should match the searched row")
    let back = app.buttons["BackButton"].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 8))
    back.tap()
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(
      (field.value as? String)?.hasPrefix("thue") == true,
      "Search query should survive opening Work, got \(String(describing: field.value))")
    XCTAssertFalse(keyboard.exists)
    captureAttachment(isPad ? "ipad-search-results" : "iphone-search-results")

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
    let searchBack = app.navigationBars.buttons["Tìm kiếm"].firstMatch
    if searchBack.exists {
      searchBack.tap()
    } else {
      goBack(in: app)
    }
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(
      (field.value as? String)?.hasPrefix("thue") == true,
      "Search query should survive opening a transaction, got \(String(describing: field.value))")

    app.buttons["search.clear"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["search.ready"].waitForExistence(timeout: 5))
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
    field.typeText("zzzz")
    XCTAssertTrue(app.descendants(matching: .any)["search.no-results"].waitForExistence(timeout: 5))
    if !isPad {
      app.buttons["search.exit"].tap()
      XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
      XCTAssertFalse(keyboard.exists)
    }
  }

  func testIPadPortraitSearchKeepsSidebarBesideResults() throws {
    guard isPad else { throw XCTSkip("iPad sidebar") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let inbox = app.buttons["navigation.inbox"]
    XCTAssertTrue(inbox.waitForExistence(timeout: 10))
    app.openSearch()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(inbox.isHittable)
    XCTAssertLessThan(inbox.frame.maxX, field.frame.minX)
    field.tap()
    field.typeText("thue")
    let work = app.buttons["search.row.work.rent-draft"]
    XCTAssertTrue(work.waitForExistence(timeout: 5))
    XCTAssertLessThan(inbox.frame.maxX, work.frame.midX)
    captureAttachment("ipad-portrait-search")
  }

  func testPhoneTransactionZoomReturnsToSelectedDockPage() throws {
    guard !isPad else { throw XCTSkip("iPhone dock") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples", "-prototype-appearance", "light",
    ]
    app.launch()
    let transactions = app.buttons["navigation.transactions"]
    XCTAssertTrue(transactions.waitForExistence(timeout: 8))
    transactions.tap()
    let row = app.buttons["transactions.row.rent-oct"]
    XCTAssertTrue(row.waitForExistence(timeout: 8))
    XCTAssertTrue(transactions.isSelected)
    captureAttachment("iphone-transactions")
    row.tap()
    let detail = app.staticTexts["source.detail.title.rent-oct"]
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    for id in ["source.import", "source.category", "source.labels"] {
      XCTAssertTrue(app.descendants(matching: .any)[id].exists, id)
    }
    XCTAssertFalse(app.buttons["source.close"].exists)
    captureAttachment("iphone-transaction-source")
    let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
    let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
    top.press(forDuration: 0.1, thenDragTo: bottom)
    XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
    XCTAssertTrue(transactions.isSelected)
    XCTAssertTrue(row.isHittable)
    row.tap()
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    app.dismissTopSheet()
    XCTAssertTrue(row.isHittable)
  }

  func testPhoneInboxMetadataAndChatMarkdown() throws {
    guard !isPad else { throw XCTSkip("iPhone dock") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples", "-prototype-appearance", "dark",
    ]
    app.launch()
    let inbox = app.buttons["navigation.inbox"]
    XCTAssertTrue(inbox.waitForExistence(timeout: 8))
    captureAttachment("iphone-work-list")
    inbox.tap()
    XCTAssertTrue(app.buttons["inbox.row.rent-proposal"].waitForExistence(timeout: 5))
    captureAttachment("iphone-inbox-list")
    app.buttons["inbox.row.rent-proposal"].tap()
    let inboxDetail = app.descendants(matching: .any)["inbox.detail.rent-proposal"]
    XCTAssertTrue(inboxDetail.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Bản nháp tự động hóa"].exists)
    XCTAssertFalse(app.buttons["Gợi ý"].exists)
    XCTAssertFalse(app.buttons["Đã đọc"].exists)
    XCTAssertFalse(app.staticTexts["Đã đọc"].exists)
    captureAttachment("iphone-inbox-detail")
    let contextChat = app.buttons["chat.context.inbox"]
    XCTAssertGreaterThanOrEqual(contextChat.frame.width, 44)
    XCTAssertGreaterThanOrEqual(contextChat.frame.height, 44)
    contextChat.tap()
    XCTAssertTrue(app.buttons["chat.samplePrompt"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.descendants(matching: .any)["chat.attachment"].exists)
    app.buttons["chat.samplePrompt"].tap()
    XCTAssertTrue(app.staticTexts["Trước khi duyệt"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Kiểm tra các giao dịch được dẫn nguồn."].exists)
    captureAttachment("iphone-chat-markdown")
    app.buttons["draft.review.close"].tap()
    let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
    let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
    top.press(forDuration: 0.1, thenDragTo: bottom)
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForNonExistence(timeout: 5))
    XCTAssertTrue(inboxDetail.waitForExistence(timeout: 5))
    app.buttons["BackButton"].firstMatch.tap()
    openSecondary("settings", in: app)
    XCTAssertTrue(app.buttons["settings.appearance.menu"].waitForExistence(timeout: 8))
    captureAttachment("iphone-settings-sections")
  }

  func testPhoneDockAndAccountSettings() throws {
    guard !isPad else { throw XCTSkip("iPhone dock") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-account-demo",
      "-prototype-appearance", "dark",
    ]
    app.launch()
    let dock = [
      "navigation.inbox", "navigation.work", "navigation.transactions", "navigation.more",
      "dock.add",
    ].map { app.buttons[$0] }
    XCTAssertTrue(dock[0].waitForExistence(timeout: 8))
    let collapsed = dock[0].frame.union(dock[3].frame).insetBy(dx: -4, dy: 0)
    let workRow = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(workRow.waitForExistence(timeout: 5))
    let workRowHeight = workRow.frame.height
    for (left, right) in zip(dock, dock.dropFirst()) {
      XCTAssertLessThan(left.frame.midX, right.frame.midX)
    }
    dock[4].tap()
    let agent = app.buttons["chat.open"]
    let transaction = app.buttons["dock.transaction"]
    XCTAssertTrue(agent.waitForExistence(timeout: 5))
    XCTAssertLessThan(agent.frame.minY, transaction.frame.minY)
    let image = app.buttons["dock.transaction.photo"]
    let task = app.buttons["dock.task.create"]
    XCTAssertLessThan(transaction.frame.midY, image.frame.midY)
    XCTAssertLessThan(image.frame.midY, task.frame.midY)
    XCTAssertFalse(dock[1].exists, "Expanded Add panel replaces the collapsed navigation")
    captureAttachment("iphone-dock-add")
    transaction.tap()
    XCTAssertTrue(app.textFields["entry.amount"].waitForExistence(timeout: 8))
    app.buttons["entry.cancel"].tap()
    XCTAssertTrue(dock[3].waitForExistence(timeout: 5))
    dock[3].tap()
    let settings = app.buttons["menu.settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 5))
    let expanded = app.descendants(matching: .any)["dock.destinations"].frame
    XCTAssertEqual(expanded.minX, collapsed.minX, accuracy: 4)
    XCTAssertEqual(expanded.width, collapsed.width, accuracy: 4)
    captureAttachment("iphone-dock-more")
    settings.tap()
    let account = app.buttons["settings.account"]
    XCTAssertTrue(account.waitForExistence(timeout: 5))
    let appearance = app.buttons["settings.appearance.menu"]
    let notifications = app.buttons["settings.notifications"]
    XCTAssertEqual(account.frame.height, appearance.frame.height, accuracy: 2)
    XCTAssertEqual(notifications.frame.height, workRowHeight, accuracy: 2)
    XCTAssertFalse(app.buttons["settings.sync"].exists)
    captureAttachment("iphone-settings-profile")
    account.tap()
    let email = app.descendants(matching: .any)["settings.account.email"]
    let methods = app.descendants(matching: .any)["settings.account.methods"]
    XCTAssertTrue(email.waitForExistence(timeout: 5))
    XCTAssertTrue((email.label + (email.value as? String ?? "")).contains("minh.an@example.com"))
    XCTAssertTrue((methods.label + (methods.value as? String ?? "")).contains("Apple, Google"))
    captureAttachment("iphone-settings-account")
    goBack(in: app)
    app.buttons["settings.notifications"].tap()
    let quietHours = app.switches["settings.notifications.schedule"]
    XCTAssertTrue(quietHours.waitForExistence(timeout: 5))
    captureAttachment("iphone-settings-notifications")
  }

  func testPhoneCreatesTaskBelowTransactionActions() throws {
    guard !isPad else { throw XCTSkip("iPhone dock") }
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    let add = app.buttons["dock.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 8))
    add.tap()
    app.buttons["dock.task.create"].tap()
    let title = app.textFields["task.editor.title"]
    let save = app.buttons["task.editor.save"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    XCTAssertFalse(save.isEnabled)
    title.tap()
    title.typeText("Check next payment")
    save.tap()
    let task = app.buttons.matching(
      NSPredicate(
        format: "identifier BEGINSWITH 'work.row.tasks.' AND label CONTAINS 'Check next payment'")
    ).firstMatch
    XCTAssertTrue(task.waitForExistence(timeout: 5))
    task.tap()
    let complete = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'task.toggle.'")
    ).firstMatch
    XCTAssertTrue(complete.waitForExistence(timeout: 5))
    complete.tap()
    XCTAssertEqual(complete.label, "Mark as to do")
    let actions = app.buttons["task.actions"]
    actions.tap()
    app.buttons["task.edit"].tap()
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    XCTAssertEqual(title.value as? String, "Check next payment")
    let due = app.switches["task.editor.hasDueDate"]
    due.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["task.editor.dueDate"].firstMatch.waitForExistence(timeout: 5)
    )
    captureAttachment("iphone-task-edit")
    save.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["task.detail.dueDate"].waitForExistence(timeout: 5))
    actions.tap()
    app.buttons["task.delete"].tap()
    app.buttons.matching(identifier: "task.delete.confirm").firstMatch.tap()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 5))
    XCTAssertFalse(task.exists)
  }

  func testPhoneOfflineAccountKeepsSyncStateReadable() throws {
    guard !isPad else { throw XCTSkip("iPhone dock") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-prototype-account-demo",
      "-prototype-account-offline", "-prototype-appearance", "dark",
    ]
    app.launch()
    openSecondary("settings", in: app)
    let offline = app.descendants(matching: .any)["settings.account.offline"]
    XCTAssertTrue(offline.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["settings.account"].isHittable)
    XCTAssertFalse(app.staticTexts["Minh An"].exists)
    XCTAssertTrue(app.descendants(matching: .any)["settings.sync"].exists)
    captureAttachment("iphone-settings-offline")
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
    if isPad && !app.buttons["chat.open"].isHittable {
      _ = tapIdentifier("navigation.chat", in: app)
    } else {
      app.openMainAgent()
    }
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForExistence(timeout: 8))
    audit("chat")
    app.closeAgent()
    app.openSearch()
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 8))
    audit("search")
    if !isPad { app.buttons["search.exit"].tap() }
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
    let back = app.buttons["BackButton"].firstMatch
    if back.waitForExistence(timeout: 3) {
      back.tap()
    }
  }

  private func captureAttachment(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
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
