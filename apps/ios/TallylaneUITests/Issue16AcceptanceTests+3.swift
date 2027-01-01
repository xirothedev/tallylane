import UIKit
import XCTest

extension Issue16AcceptanceTests {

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
      app.openWork()
      XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
      capture(app, name: "ipad-work-detail-\(appearance)")
      app.buttons["navigation.inbox"].tap()
      XCTAssertTrue(element("inbox.row.spending-finding", in: app).waitForExistence(timeout: 5))
      element("inbox.row.spending-finding", in: app).tap()
      XCTAssertTrue(element("inbox.detail.spending-finding", in: app).waitForExistence(timeout: 5))
      capture(app, name: "ipad-inbox-detail-\(appearance)")
      app.terminate()
    }
  }

  func testPhoneUnifiedConversationAndAttachmentReplacement() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.buttons["navigation.inbox"].tap()
    openInbox("rent-proposal", in: app)
    openContext(in: app)
    send("alpha", in: app)
    // The first sample reply brings a draft and opens its review in place of the composer.
    let closeReview = app.buttons["draft.review.close"]
    XCTAssertTrue(closeReview.waitForExistence(timeout: 5))
    closeReview.tap()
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
    openInbox("suggestion-cash", in: app)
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

  func testPhoneMainChatSwipeRestoresTransactionDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    let transactions = app.buttons["navigation.transactions"]
    XCTAssertTrue(transactions.waitForExistence(timeout: 10))
    transactions.tap()
    let row = element("transactions.row.rent-oct", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    XCTAssertTrue(element("source.detail", in: app).waitForExistence(timeout: 5))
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
    XCTAssertTrue(element("source.detail", in: app).waitForExistence(timeout: 5))
    XCTAssertFalse(chat.exists)
    XCTAssertTrue(transactions.isSelected)
    app.openMainAgent()
    XCTAssertTrue(chat.waitForExistence(timeout: 5))
  }
}
