import UIKit
import XCTest

extension Issue16AcceptanceTests {

  func testIPadPortraitMainChatRestoresInboxDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    guard UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory else {
      throw XCTSkip("Requires a Simulator accessibility text size")
    }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    let row = element("inbox.row.suggestion-cash", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let detail = element("inbox.detail.suggestion-cash", in: app)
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
    app.openWork()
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
    let row = element("inbox.row.suggestion-cash", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let detail = element("inbox.detail.suggestion-cash", in: app)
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
    app.openWork()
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
    let one = element("inbox.row.suggestion-cash", in: app)
    let plural = element("inbox.row.suggestion-recurring", in: app)
    XCTAssertTrue(one.waitForExistence(timeout: 10))
    XCTAssertTrue(one.label.contains("1 day ago"), one.label)
    reveal(plural, in: app)
    XCTAssertTrue(plural.label.contains("4 days ago"), plural.label)
    XCTAssertTrue((one.value as? String ?? "").contains("Unread"))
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
      XCTAssertTrue(element("overview.content", in: app).waitForExistence(timeout: 10))
      capture(app, name: "phone-overview-\(appearance)")
      app.openWork()
      XCTAssertTrue(element("work.content", in: app).waitForExistence(timeout: 10))
      capture(app, name: "phone-work-\(appearance)")
      app.buttons["navigation.inbox"].tap()
      XCTAssertTrue(element("inbox.row.suggestion-cash", in: app).waitForExistence(timeout: 5))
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
}
