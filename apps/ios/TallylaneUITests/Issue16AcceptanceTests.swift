import UIKit
import XCTest

@MainActor
final class Issue16AcceptanceTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  func testPhoneRootTitlesUseCompactNavigationBounds() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    assertCompactTitle("Công việc", in: app)
    app.buttons["navigation.inbox"].tap()
    assertCompactTitle("Hộp thư", in: app)
  }

  func testPhoneInboxRowsAreCompactAccessibleAndOpenDetails() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    let unread = element("inbox.row.rent-proposal", in: app)
    let read = element("inbox.row.sample-result", in: app)
    XCTAssertTrue(unread.waitForExistence(timeout: 10))
    for _ in 0..<4 where !read.exists { app.swipeUp() }
    XCTAssertTrue(read.exists)
    XCTAssertLessThan(unread.frame.height, app.frame.height * 0.12)
    XCTAssertGreaterThanOrEqual(unread.frame.height, 44)
    let unreadDescription = unread.label + " " + (unread.value as? String ?? "")
    let readDescription = read.label + " " + (read.value as? String ?? "")
    XCTAssertTrue(unreadDescription.contains("Chưa đọc"), unreadDescription)
    XCTAssertTrue(readDescription.contains("Đã đọc"), readDescription)
    unread.tap()
    XCTAssertTrue(element("inbox.detail.rent-proposal", in: app).waitForExistence(timeout: 5))
  }

  func testWorkAndInboxRowsShareCompactGeometryAndWorkDescription() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    let work = element("work.row.automations.rent-draft", in: app)
    XCTAssertTrue(work.waitForExistence(timeout: 10))
    let workFrame = work.frame
    let description = work.label + " " + (work.value as? String ?? "")
    XCTAssertTrue(description.contains("Theo dõi tiền thuê nhà"), description)
    XCTAssertTrue(description.contains("ngày 1 hằng tháng"), description)
    XCTAssertTrue(description.contains("Chờ duyệt"), description)
    XCTAssertFalse(element("work.row.suggested.review-coverage", in: app).exists)
    XCTAssertFalse(element("work.more.automations", in: app).exists)
    app.buttons["navigation.inbox"].tap()
    let inbox = element("inbox.row.task-check", in: app)
    XCTAssertTrue(inbox.waitForExistence(timeout: 5))
    XCTAssertEqual(workFrame.height, inbox.frame.height, accuracy: 2)
    XCTAssertEqual(workFrame.minX, inbox.frame.minX, accuracy: 2)
    XCTAssertGreaterThanOrEqual(workFrame.height, 44)
  }

  func testInboxTaskStatusIsSeparateFromReadAndPublicationAgeFits() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    let todo = element("inbox.row.task-check", in: app)
    let progress = element("inbox.row.task-period", in: app)
    let done = element("inbox.row.task-draft", in: app)
    let draft = element("inbox.row.rent-proposal", in: app)
    XCTAssertTrue(todo.waitForExistence(timeout: 10))
    func description(_ row: XCUIElement) -> String {
      row.label + " " + (row.value as? String ?? "")
    }
    XCTAssertTrue(description(todo).contains("Chưa đọc"))
    XCTAssertTrue(description(todo).contains("Chưa xong"))
    XCTAssertTrue(description(progress).contains("Đang thực hiện"))
    reveal(done, in: app)
    XCTAssertTrue(description(done).contains("Đã đọc"))
    XCTAssertTrue(description(done).contains("Đã xong"))
    reveal(draft, in: app)
    XCTAssertFalse(description(draft).contains("Chưa xong"))
    let age = element("inbox.age.task-period", in: app)
    XCTAssertTrue(age.exists)
    XCTAssertGreaterThan(age.frame.minX, progress.frame.midX)
    XCTAssertLessThanOrEqual(age.frame.maxX, progress.frame.maxX)
    let title = app.staticTexts["Chọn kỳ muốn xem lại"]
    XCTAssertTrue(title.exists)
    XCTAssertLessThanOrEqual(title.frame.maxX, age.frame.minX)
    XCTAssertLessThan(abs(title.frame.midY - age.frame.midY), 12)
    let summary = app.staticTexts["Việc cần làm"]
    XCTAssertTrue(summary.exists)
    XCTAssertGreaterThan(summary.frame.maxX, title.frame.maxX)
    XCTAssertTrue(description(progress).contains("1 ngày trước"), description(progress))
  }

  func testIPadWideInboxAndWorkSelection() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = launch()
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    app.buttons["navigation.inbox"].tap()
    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))
    element("inbox.row.task-period", in: app).tap()
    XCTAssertTrue(element("inbox.detail.task-period", in: app).waitForExistence(timeout: 5))
    app.buttons["navigation.work"].tap()
    XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 5))
    element("work.row.automations.weekly-check", in: app).tap()
    XCTAssertTrue(element("work.detail.weekly-check", in: app).waitForExistence(timeout: 5))
  }

  func testIPadAccessibilitySizeNavigationAndRows() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    guard UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory else {
      throw XCTSkip("Requires a Simulator accessibility text size")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    let work = app.buttons["navigation.work"]
    let inbox = app.buttons["navigation.inbox"]
    let chat = app.buttons["navigation.chat"]
    XCTAssertTrue(work.waitForExistence(timeout: 10))
    XCTAssertEqual(work.label, "Công việc")
    XCTAssertEqual(inbox.label, "Hộp thư")
    XCTAssertEqual(chat.label, "Agent")
    XCTAssertGreaterThanOrEqual(work.frame.width, 190)
    XCTAssertTrue(inbox.isHittable)
    inbox.tap()
    let row = element("inbox.row.task-check", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    let description = row.label + " " + (row.value as? String ?? "")
    XCTAssertTrue(description.contains("Đối chiếu thông tin trước khi phân loại"), description)
    XCTAssertTrue(description.contains("Chưa xong"), description)
    XCTAssertGreaterThanOrEqual(row.frame.height, 44)
    row.tap()
    XCTAssertTrue(element("inbox.detail.task-check", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(chat.isHittable)
    chat.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    app.closeAgent()
    XCTAssertTrue(element("inbox.detail.task-check", in: app).waitForExistence(timeout: 5))
  }

  func testIPadPortraitMainChatRestoresInboxDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    guard UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory else {
      throw XCTSkip("Requires a Simulator accessibility text size")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    let row = element("inbox.row.task-check", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let detail = element("inbox.detail.task-check", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    app.buttons["navigation.chat"].tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    app.closeAgent()
    XCTAssertTrue(
      detail.waitForExistence(timeout: 5), "Main Chat should return to the same Inbox detail")
  }

  func testIPadPortraitMainChatRestoresWorkDetailViaSidebar() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    guard UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory else {
      throw XCTSkip("Requires a Simulator accessibility text size")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    let row = element("work.row.automations.rent-draft", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let detail = element("work.detail.rent-draft", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    app.buttons["navigation.chat"].tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    app.buttons["navigation.work"].tap()
    XCTAssertTrue(
      detail.waitForExistence(timeout: 5), "Sidebar return should preserve the Work detail")
  }

  func testIPadPortraitContextChatSwipeRestoresInboxDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    guard UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory else {
      throw XCTSkip("Requires a Simulator accessibility text size")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    let row = element("inbox.row.task-check", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let detail = element("inbox.detail.task-check", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let context = app.buttons["chat.context.inbox"]
    for _ in 0..<5 where !context.isHittable { detail.swipeUp() }
    XCTAssertTrue(context.isHittable)
    context.tap()
    let chat = element("chat.content", in: app)
    XCTAssertTrue(chat.waitForExistence(timeout: 5))
    let top = chat.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.01))
    let bottom = chat.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
    top.press(forDuration: 0.1, thenDragTo: bottom)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    XCTAssertFalse(chat.exists)
  }

  func testIPadChatRemainsEnabledAfterAppearanceChange() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", "light",
    ]
    app.launch()
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    let chat = app.buttons["chat.open"]
    XCTAssertTrue(chat.waitForExistence(timeout: 5))
    XCTAssertTrue(chat.isEnabled)
    XCTAssertEqual(chat.label, "Agent")
    app.buttons["prototype.menu"].tap()
    app.buttons["Tối"].tap()
    XCTAssertTrue(chat.waitForExistence(timeout: 5))
    XCTAssertTrue(chat.isEnabled)
    XCTAssertEqual(chat.label, "Agent")
    chat.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
  }

  func testEnglishInboxAgeSingularAndPlural() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    app.buttons["navigation.inbox"].tap()
    let one = element("inbox.row.task-period", in: app)
    let plural = element("inbox.row.task-draft", in: app)
    XCTAssertTrue(one.waitForExistence(timeout: 10))
    XCTAssertTrue(one.label.contains("1 day ago"), one.label)
    reveal(plural, in: app)
    XCTAssertTrue(plural.label.contains("3 days ago"), plural.label)
    XCTAssertTrue((one.value as? String ?? "").contains("Task in progress"))
  }

  private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<6 where !element.exists || !element.isHittable {
      app.swipeUp()
    }
    XCTAssertTrue(element.exists)
  }

  func testPhoneOwnerRefinementScreenshots() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    for appearance in ["dark", "light"] {
      let app = XCUIApplication()
      app.launchArguments = [
        "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
        "-prototype-appearance", appearance,
      ]
      app.launch()
      XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 10))
      capture(app, name: "phone-work-\(appearance)")
      app.buttons["navigation.inbox"].tap()
      XCTAssertTrue(element("inbox.row.task-check", in: app).waitForExistence(timeout: 5))
      capture(app, name: "phone-inbox-\(appearance)")
      app.openSearch()
      XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 5))
      capture(app, name: "phone-search-\(appearance)")
      app.openMainAgent()
      XCTAssertTrue(element("chat.composer", in: app).waitForExistence(timeout: 5))
      capture(app, name: "phone-chat-\(appearance)")
      app.closeAgent()
      XCTAssertTrue(app.textFields["search.field"].waitForExistence(timeout: 5))
      XCTAssertTrue(app.buttons["search.exit"].isHittable)
      app.terminate()
    }
  }

  func testIPadOwnerRefinementScreenshots() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    XCUIDevice.shared.orientation = .landscapeLeft
    for appearance in ["dark", "light"] {
      let app = XCUIApplication()
      app.launchArguments = [
        "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
        "-prototype-appearance", appearance,
      ]
      app.launch()
      XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
      capture(app, name: "ipad-work-detail-\(appearance)")
      app.buttons["navigation.inbox"].tap()
      XCTAssertTrue(element("inbox.row.task-period", in: app).waitForExistence(timeout: 5))
      element("inbox.row.task-period", in: app).tap()
      XCTAssertTrue(element("inbox.detail.task-period", in: app).waitForExistence(timeout: 5))
      capture(app, name: "ipad-inbox-detail-\(appearance)")
      app.terminate()
    }
  }

  private func capture(_ app: XCUIApplication, name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func assertCompactTitle(_ title: String, in app: XCUIApplication) {
    let bar = app.navigationBars[title]
    XCTAssertTrue(bar.waitForExistence(timeout: 10))
    let text = bar.staticTexts[title]
    XCTAssertTrue(text.waitForExistence(timeout: 5))
    XCTAssertGreaterThanOrEqual(text.frame.minY, bar.frame.minY)
    XCTAssertLessThan(
      text.frame.minY - bar.frame.minY, 45,
      "Root title should be in the compact toolbar area rather than below a blank toolbar row"
    )
  }

  func testPhoneUnifiedConversationAndAttachmentReplacement() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    openInbox("rent-proposal", in: app)
    openContext(in: app)
    send("alpha", in: app)
    typeDraft("draft a", in: app)
    app.closeAgent()
    XCTAssertTrue(element("inbox.detail.rent-proposal", in: app).waitForExistence(timeout: 5))
    back(in: app)

    openInbox("spending-finding", in: app)
    openContext(in: app)
    XCTAssertTrue(app.staticTexts["alpha"].exists)
    XCTAssertEqual(app.descendants(matching: .any)["chat.composer"].value as? String, "draft a")
    XCTAssertTrue(element("chat.attachment", in: app).exists)
    app.closeAgent()
    back(in: app)

    openInbox("rent-proposal", in: app)
    openContext(in: app)
    XCTAssertTrue(app.staticTexts["alpha"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.descendants(matching: .any)["chat.composer"].value as? String, "draft a")
    XCTAssertTrue(app.buttons["chat.attachment.keep"].exists)
    let composer = app.descendants(matching: .any)["chat.composer"]
    composer.tap()
    app.sendAgentDraft()
    XCTAssertEqual(composer.value as? String, "draft a")
    app.buttons["chat.attachment.keep"].tap()
    XCTAssertFalse(app.buttons["chat.attachment.keep"].exists)
    app.closeAgent()
    back(in: app)

    app.openMainAgent()
    XCTAssertTrue(app.staticTexts["alpha"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.descendants(matching: .any)["chat.composer"].value as? String, "draft a")
    app.buttons["chat.attachment.remove"].tap()
    XCTAssertFalse(element("chat.attachment", in: app).exists)
    app.closeAgent()
  }

  func testPhoneSwipeDismissRestoresInboxDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    openInbox("rent-proposal", in: app)
    openContext(in: app)
    let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
    let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
    top.press(forDuration: 0.1, thenDragTo: bottom)
    XCTAssertTrue(element("inbox.detail.rent-proposal", in: app).waitForExistence(timeout: 5))
    XCTAssertFalse(element("chat.content", in: app).exists)
  }

  func testPhoneItemContextChatShowsDraftCardWithoutActivation() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    openInbox("rent-proposal", in: app)
    openContext(in: app)
    send("draft item", in: app)
    XCTAssertTrue(element("chat.draft", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["draft.approve.chat-draft"].exists)
    XCTAssertFalse(app.buttons["draft.run.chat-draft"].exists)
  }

  func testPhoneChatAttachmentAtAccessibilityTextSize() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
    ]
    app.launch()
    let mainChat = app.revealMainAgent()
    XCTAssertTrue(mainChat.waitForExistence(timeout: 10))
    XCTAssertTrue(mainChat.isHittable)
    mainChat.tap()
    let composer = element("chat.composer", in: app)
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    XCTAssertTrue(composer.isHittable)
    app.closeAgent()
    app.buttons["navigation.inbox"].tap()
    openInbox("task-check", in: app)
    openContext(in: app)
    let attachment = element("chat.attachment", in: app)
    let remove = app.buttons["chat.attachment.remove"]
    XCTAssertTrue(attachment.waitForExistence(timeout: 5))
    XCTAssertTrue(remove.isHittable)
    XCTAssertTrue(composer.isHittable)
    remove.tap()
    XCTAssertFalse(attachment.exists)
    XCTAssertTrue(composer.isHittable)
  }

  func testPhoneMainChatSwipeRestoresInboxDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    openInbox("rent-proposal", in: app)
    app.openMainAgent()
    let chat = element("chat.content", in: app)
    XCTAssertTrue(chat.waitForExistence(timeout: 5))
    let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
    let shortPull = top.withOffset(CGVector(dx: 0, dy: 64))
    top.press(
      forDuration: 0.1, thenDragTo: shortPull, withVelocity: .slow, thenHoldForDuration: 0.3)
    XCTAssertTrue(chat.isHittable, "Releasing a short pull should leave Chat open")
    XCTAssertTrue(element("chat.composer", in: app).isHittable)

    let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
    top.press(forDuration: 0.1, thenDragTo: bottom)
    XCTAssertTrue(element("inbox.detail.rent-proposal", in: app).waitForExistence(timeout: 5))
    XCTAssertFalse(chat.exists)
    XCTAssertTrue(app.buttons["navigation.inbox"].isSelected)
    app.openMainAgent()
    XCTAssertTrue(chat.waitForExistence(timeout: 5))
  }

  func testPhoneVietnameseDraftSurvivesClose() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.openMainAgent()
    let composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    composer.tap()
    let text = "Chi tiêu tháng này"
    composer.typeText(text)
    XCTAssertEqual(composer.value as? String, text)
    app.closeAgent()
    app.openMainAgent()
    XCTAssertEqual(app.descendants(matching: .any)["chat.composer"].value as? String, text)
  }

  func testIPadReturnPreservesSelectedDetailAndScroll() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = launch()
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    element("work.row.automations.weekly-check", in: app).tap()
    let detail = element("work.detail.weekly-check", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let citation = element("citations.weekly-check", in: app)
    for _ in 0..<5 where !citation.isHittable { detail.swipeUp() }
    XCTAssertTrue(citation.isHittable)
    let previousY = citation.frame.midY
    let before = XCTAttachment(screenshot: app.screenshot())
    before.name = "ipad-selected-detail-before-main-chat"
    before.lifetime = .keepAlways
    add(before)
    app.openMainAgent()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    app.closeAgent()
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    XCTAssertTrue(
      citation.isHittable, "Scrolled citation should remain reachable without scrolling again")
    XCTAssertEqual(citation.frame.midY, previousY, accuracy: 8)
  }

  func testIPadContextPanelRestoresSelectedDetailAndDraft() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = launch()
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    element("work.row.automations.weekly-check", in: app).tap()
    let detail = element("work.detail.weekly-check", in: app)
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let context = app.buttons["chat.context.work"]
    for _ in 0..<5 where !context.isHittable { detail.swipeUp() }
    XCTAssertTrue(context.isHittable)
    context.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(detail.exists)
    let capture = XCTAttachment(screenshot: app.screenshot())
    capture.name = "ipad-selected-context-chat"
    capture.lifetime = .keepAlways
    add(capture)
    typeDraft("ipad draft", in: app)
    app.closeAgent()
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    for _ in 0..<5 where !context.isHittable { detail.swipeUp() }
    context.tap()
    XCTAssertEqual(app.descendants(matching: .any)["chat.composer"].value as? String, "ipad draft")
    app.closeAgent()
    XCTAssertTrue(detail.exists)
  }

  private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    return app
  }

  private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: identifier).firstMatch
  }

  private func openInbox(_ id: String, in app: XCUIApplication) {
    let row = element("inbox.row.\(id)", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    XCTAssertTrue(element("inbox.detail.\(id)", in: app).waitForExistence(timeout: 5))
  }

  private func openContext(in app: XCUIApplication) {
    let button = app.buttons["chat.context.inbox"]
    for _ in 0..<5 where !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
    XCTAssertTrue(button.isHittable)
    button.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
  }

  private func send(_ text: String, in app: XCUIApplication) {
    typeDraft(text, in: app)
    app.sendAgentDraft()
    XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5))
  }

  private func typeDraft(_ text: String, in app: XCUIApplication) {
    let composer = app.descendants(matching: .any)["chat.composer"]
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    composer.tap()
    composer.typeText(text)
    XCTAssertEqual(composer.value as? String, text)
  }

  private func back(in app: XCUIApplication) {
    let backButton = app.navigationBars.buttons.firstMatch
    XCTAssertTrue(backButton.waitForExistence(timeout: 5))
    backButton.tap()
    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))
  }
}
