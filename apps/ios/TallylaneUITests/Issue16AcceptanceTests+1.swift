import UIKit
import XCTest

extension Issue16AcceptanceTests {

  func testPhoneRootTitlesUseCompactNavigationBounds() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    assertCompactTitle("Tổng quan", in: app)
    app.openWork()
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
    let other = element("inbox.row.spending-finding", in: app)
    XCTAssertTrue(unread.waitForExistence(timeout: 10))
    XCTAssertTrue(other.exists)
    XCTAssertLessThan(unread.frame.height, app.frame.height * 0.12)
    XCTAssertGreaterThanOrEqual(unread.frame.height, 44)
    let unreadDescription = unread.label + " " + (unread.value as? String ?? "")
    XCTAssertTrue(unreadDescription.contains("Chưa đọc"), unreadDescription)
    unread.tap()
    XCTAssertTrue(element("inbox.detail.rent-proposal", in: app).waitForExistence(timeout: 5))
    back(in: app)
    // Opening an item marks only that item as read.
    let readDescription = unread.label + " " + (unread.value as? String ?? "")
    let otherDescription = other.label + " " + (other.value as? String ?? "")
    XCTAssertTrue(readDescription.contains("Đã đọc"), readDescription)
    XCTAssertTrue(otherDescription.contains("Chưa đọc"), otherDescription)
    // Finished results belong to their automation, not to the list of decisions.
    for _ in 0..<4 { app.swipeUp() }
    XCTAssertFalse(element("inbox.row.sample-result", in: app).exists)
  }

  func testWorkAndInboxRowsShareCompactGeometryAndWorkDescription() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    app.openWork()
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
    let inbox = element("inbox.row.suggestion-cash", in: app)
    XCTAssertTrue(inbox.waitForExistence(timeout: 5))
    XCTAssertEqual(workFrame.height, inbox.frame.height, accuracy: 2)
    XCTAssertEqual(workFrame.minX, inbox.frame.minX, accuracy: 2)
    XCTAssertGreaterThanOrEqual(workFrame.height, 44)
  }

  func testInboxTaskStatusIsSeparateFromReadAndPublicationAgeFits() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("iPhone flow") }
    XCUIDevice.shared.orientation = .portrait
    let app = launch()
    func description(_ row: XCUIElement) -> String {
      row.label + " " + (row.value as? String ?? "")
    }
    // Task status is shown where the tasks are, in Work.
    app.openWork()
    for (id, status) in [
      ("check-source", "Chưa xong"), ("set-period", "Đang thực hiện"), ("review-draft", "Đã xong"),
    ] {
      let row = element("work.row.tasks.\(id)", in: app)
      reveal(row, in: app)
      XCTAssertTrue(description(row).contains(status), description(row))
      XCTAssertFalse(description(row).contains("đọc"), description(row))
    }
    // The Inbox shows read state and age for decisions, and no accepted tasks.
    app.buttons["navigation.inbox"].tap()
    let pending = element("inbox.row.suggestion-cash", in: app)
    XCTAssertTrue(pending.waitForExistence(timeout: 10))
    XCTAssertTrue(description(pending).contains("Chưa đọc"))
    XCTAssertFalse(description(pending).contains("Chưa xong"))
    XCTAssertTrue(description(pending).contains("1 ngày trước"), description(pending))
    // The row's combined element carries the same identifier, so match the text itself.
    let age = app.staticTexts.matching(
      NSPredicate(format: "identifier == 'inbox.age.suggestion-cash' AND label == '1 ngày trước'")
    ).firstMatch
    XCTAssertTrue(age.exists)
    XCTAssertGreaterThan(age.frame.minX, pending.frame.midX)
    XCTAssertLessThanOrEqual(age.frame.maxX, pending.frame.maxX)
    let title = pending.staticTexts["Xem lại chi tiêu tiền mặt"].firstMatch
    XCTAssertTrue(title.exists)
    let summary = pending.staticTexts["Gợi ý bổ sung danh mục còn thiếu"].firstMatch
    XCTAssertTrue(summary.exists)
    XCTAssertLessThanOrEqual(title.frame.maxY, age.frame.minY + 1)
    XCTAssertLessThanOrEqual(summary.frame.maxX, age.frame.minX)
    XCTAssertLessThan(abs(summary.frame.midY - age.frame.midY), 12)
    for id in ["task-check", "task-period", "task-draft"] {
      XCTAssertFalse(element("inbox.row.\(id)", in: app).exists, id)
    }
  }

  func testIPadWideInboxAndWorkSelection() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad flow") }
    XCUIDevice.shared.orientation = .landscapeLeft
    let app = launch()
    app.openWork()
    XCTAssertTrue(element("prototype.wideLayout", in: app).waitForExistence(timeout: 10))
    app.buttons["navigation.inbox"].tap()
    XCTAssertTrue(element("inbox.content", in: app).waitForExistence(timeout: 5))
    element("inbox.row.spending-finding", in: app).tap()
    XCTAssertTrue(element("inbox.detail.spending-finding", in: app).waitForExistence(timeout: 5))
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
    let row = element("inbox.row.suggestion-cash", in: app)
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    let description = row.label + " " + (row.value as? String ?? "")
    XCTAssertTrue(description.contains("Gợi ý bổ sung danh mục còn thiếu"), description)
    XCTAssertTrue(description.contains("Chưa đọc"), description)
    XCTAssertGreaterThanOrEqual(row.frame.height, 44)
    row.tap()
    XCTAssertTrue(element("inbox.detail.suggestion-cash", in: app).waitForExistence(timeout: 5))
    XCTAssertTrue(chat.isHittable)
    chat.tap()
    XCTAssertTrue(element("chat.content", in: app).waitForExistence(timeout: 5))
    app.closeAgent()
    XCTAssertTrue(element("inbox.detail.suggestion-cash", in: app).waitForExistence(timeout: 5))
  }
}
