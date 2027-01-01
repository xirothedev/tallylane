import XCTest

@MainActor
final class ChatThreadFlowUITests: XCTestCase {
  func testWelcomeComposerMenuAndThreadReplySummary() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", "light", "-prototype-scenario", "samples",
    ]
    app.launch()
    app.openMainAgent()
    XCTAssertTrue(app.descendants(matching: .any)["chat.welcome"].waitForExistence(timeout: 10))
    XCTAssertTrue(
      app.descendants(matching: .any)["chat.welcome.stepper"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["chat.tip.recurring"].exists)
    XCTAssertTrue(app.buttons["chat.threads.open"].exists)

    let composer = app.descendants(matching: .any)["chat.composer"].firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    app.buttons["chat.attachment.add"].tap()
    XCTAssertTrue(app.buttons["chat.attachment.photo"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["chat.plus.file"].exists)
    XCTAssertTrue(app.buttons["chat.plus.connectors"].exists)
    XCTAssertTrue(app.buttons["chat.plus.skills"].exists)
    XCTAssertTrue(app.buttons["chat.plus.automation"].exists)
    app.tap()

    composer.tap()
    composer.typeText(
      "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch.\n")
    let chip = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "chat.thread.chip.")
    ).firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: 30))
    chip.tap()
    let header = app.descendants(matching: .any)["chat.thread.header"]
    XCTAssertTrue(header.waitForExistence(timeout: 10))
    XCTAssertTrue(app.descendants(matching: .any)["chat.thread.progress"].exists)
    let reply = app.descendants(matching: .any)["chat.thread.composer"].firstMatch
    XCTAssertTrue(reply.waitForExistence(timeout: 10))
    reply.tap()
    reply.typeText("Tiếp tục trong luồng\n")
    XCTAssertTrue(app.staticTexts["Tiếp tục trong luồng"].waitForExistence(timeout: 15))
    app.buttons["chat.thread.back"].tap()
    let summary = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "chat.thread.summary.")
    ).firstMatch
    XCTAssertTrue(summary.waitForExistence(timeout: 30))
  }
}
