import UIKit
import XCTest

extension QAScreenshotTests {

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
    app.openWork()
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
    let dockState = assertLabelledDock(app)
    openAddPanelAndReturn(app, dock: dockState.dock)
    app.openSettings()
    assertAccountSettings(app, workRowHeight: dockState.workRowHeight)
  }

  struct DockSnapshot {
    let dock: [XCUIElement]
    let workRowHeight: CGFloat
  }

  func assertLabelledDock(_ app: XCUIApplication) -> DockSnapshot {
    let labels = [
      ("navigation.overview", "Tổng quan"), ("navigation.transactions", "Giao dịch"),
      ("navigation.inbox", "Hộp thư"), ("navigation.work", "Công việc"),
    ]
    let dock = labels.map { app.buttons[$0.0] } + [app.buttons["dock.add"]]
    XCTAssertTrue(dock[0].waitForExistence(timeout: 8))
    XCTAssertTrue(dock[0].isSelected, "The app opens on Overview")
    for (button, label) in zip(dock, labels.map(\.1)) {
      XCTAssertEqual(button.label, label)
      XCTAssertGreaterThanOrEqual(button.frame.width, 44, label)
      XCTAssertGreaterThanOrEqual(button.frame.height, 44, label)
    }
    XCTAssertFalse(app.buttons["navigation.more"].exists, "No destination hides in a menu")
    // Every item, Add included, sits on one row without overlapping its neighbour.
    for (left, right) in zip(dock, dock.dropFirst()) {
      XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX)
      XCTAssertEqual(left.frame.midY, right.frame.midY, accuracy: 4)
    }
    app.openWork()
    let workRow = app.buttons["work.row.automations.rent-draft"]
    XCTAssertTrue(workRow.waitForExistence(timeout: 5))
    return DockSnapshot(dock: dock, workRowHeight: workRow.frame.height)
  }

  func openAddPanelAndReturn(_ app: XCUIApplication, dock: [XCUIElement]) {
    dock[4].tap()
    let transaction = app.buttons["dock.transaction"]
    XCTAssertTrue(transaction.waitForExistence(timeout: 5))
    let image = app.buttons["dock.transaction.photo"]
    let task = app.buttons["dock.task.create"]
    XCTAssertLessThan(transaction.frame.midY, image.frame.midY)
    XCTAssertLessThan(image.frame.midY, task.frame.midY)
    for id in ["dock.document.create", "dock.automation.create"] {
      XCTAssertLessThan(task.frame.midY, app.buttons[id].frame.midY, id)
    }
    XCTAssertFalse(dock[1].exists, "Expanded Add panel replaces the collapsed navigation")
    captureAttachment("iphone-dock-add")
    transaction.tap()
    XCTAssertTrue(app.textFields["entry.amount"].waitForExistence(timeout: 8))
    app.buttons["entry.cancel"].tap()
    XCTAssertTrue(dock[3].waitForExistence(timeout: 5))
  }

  func assertAccountSettings(_ app: XCUIApplication, workRowHeight: CGFloat) {
    let account = app.buttons["settings.account"]
    XCTAssertTrue(account.waitForExistence(timeout: 5))
    let appearance = app.buttons["settings.appearance.menu"]
    let notifications = app.buttons["settings.notifications"]
    XCTAssertEqual(account.frame.height, appearance.frame.height, accuracy: 2)
    XCTAssertEqual(notifications.frame.height, workRowHeight, accuracy: 2)
    XCTAssertTrue(app.buttons["settings.sync"].exists, "Sync opens from Settings")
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
}
