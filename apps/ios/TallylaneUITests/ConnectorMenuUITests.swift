import XCTest

@MainActor final class ConnectorMenuUITests: XCTestCase {
  func testPlusMenuOpensUnavailableConnectorsSkillsAndFile() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", "empty", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    app.openMainAgent()
    XCTAssertTrue(app.buttons["chat.attachment.add"].waitForExistence(timeout: 8))
    app.buttons["chat.attachment.add"].tap()
    XCTAssertTrue(app.buttons["chat.plus.file"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["chat.plus.connectors"].exists)
    XCTAssertTrue(app.buttons["chat.plus.skills"].exists)
    app.buttons["chat.plus.connectors"].tap()
    XCTAssertTrue(app.staticTexts["connector.status"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["connector.row.context7"].exists)
    XCTAssertTrue(app.buttons["connector.row.context7"].label.contains("Context7"))
    XCTAssertTrue(app.buttons["connector.row.context7"].label.contains("Unavailable"))
    XCTAssertFalse(app.buttons["connector.row.context7"].isEnabled)
    app.buttons["Close"].firstMatch.tap()
    app.buttons["chat.attachment.add"].tap()
    app.buttons["chat.plus.skills"].tap()
    XCTAssertTrue(app.staticTexts["skill.list.empty"].waitForExistence(timeout: 5))
  }

  func testPlusMenuOpensTheSystemFilePicker() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", "empty", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    app.openMainAgent()
    XCTAssertTrue(app.buttons["chat.attachment.add"].waitForExistence(timeout: 8))
    app.buttons["chat.attachment.add"].tap()
    XCTAssertTrue(app.buttons["chat.plus.file"].waitForExistence(timeout: 5))
    app.buttons["chat.plus.file"].tap()
    let picker = app.descendants(matching: .any)["Browse View (Picker)"]
    let recents = app.staticTexts["Recents"]
    let cancel = app.buttons.matching(NSPredicate(format: "label == %@", "Cancel")).firstMatch
    let pickerVisible =
      picker.waitForExistence(timeout: 8)
      || recents.waitForExistence(timeout: 2)
      || cancel.waitForExistence(timeout: 2)
    XCTAssertTrue(pickerVisible, "The system file picker should open from the + menu")
    if cancel.exists {
      cancel.tap()
    }
  }

  func testPlusMenuAttachesASeededFile() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", "empty", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    app.openMainAgent()
    XCTAssertTrue(app.buttons["chat.attachment.add"].waitForExistence(timeout: 8))
    app.buttons["chat.attachment.add"].tap()
    XCTAssertTrue(app.buttons["chat.plus.file"].waitForExistence(timeout: 5))
    app.buttons["chat.plus.file"].tap()
    let picker = app.descendants(matching: .any)["Browse View (Picker)"]
    XCTAssertTrue(picker.waitForExistence(timeout: 8), "The system file picker should open")
    let browse = app.buttons["Browse"]
    if browse.waitForExistence(timeout: 3) {
      browse.tap()
    }
    let onMyPhone = app.cells["DOC.sidebar.item.On My iPhone"]
    let onMyPad = app.cells["DOC.sidebar.item.On My iPad"]
    if onMyPhone.waitForExistence(timeout: 3) {
      onMyPhone.tap()
    } else if onMyPad.waitForExistence(timeout: 1) {
      onMyPad.tap()
    }
    let file = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS %@", "tallylane-attach")
    ).firstMatch
    XCTAssertTrue(
      file.waitForExistence(timeout: 8),
      "Place tallylane-attach.txt in On My iPhone before this test")
    file.tap()
    let preview = app.staticTexts["chat.file.preview"]
    XCTAssertTrue(preview.waitForExistence(timeout: 8))
    XCTAssertEqual(preview.label, "tallylane-attach.txt")
  }
}
