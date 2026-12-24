import UIKit
import XCTest

extension Issue16AcceptanceTests {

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
}
