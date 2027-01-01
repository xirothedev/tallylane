import XCTest

@MainActor
final class BoundThreadFlowUITests: XCTestCase {
  func testAutomationRunThreadOpensFromWorkDetailAndReturnsToTheBoundItem() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", "light", "-prototype-scenario", "samples",
    ]
    app.launch()
    app.openWork()
    let row = app.buttons["work.row.automations.weekly-check"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    let detail = app.descendants(matching: .any)["work.detail.weekly-check"]
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    let run = app.buttons["draft.run.weekly-check"]
    if !run.isHittable { detail.swipeUp() }
    XCTAssertTrue(run.waitForExistence(timeout: 5))
    run.tap()
    let threads = app.descendants(matching: .any)["bound.threads"]
    if !threads.isHittable { detail.swipeUp() }
    XCTAssertTrue(threads.waitForExistence(timeout: 5))
    let thread = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "bound.thread.")
    ).firstMatch
    XCTAssertTrue(thread.waitForExistence(timeout: 5))
    thread.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["chat.thread.header"].waitForExistence(timeout: 5))
    let binding = app.descendants(matching: .any)["chat.thread.binding.weekly-check"].firstMatch
    XCTAssertTrue(binding.waitForExistence(timeout: 5))
    binding.tap()
    XCTAssertTrue(app.buttons["Chạy thử"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Xem lại chi tiêu hằng tuần"].waitForExistence(timeout: 5))
  }
}
