import UIKit
import XCTest

extension Issue16AcceptanceTests {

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
    app.openWork()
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
    app.openWork()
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
}
