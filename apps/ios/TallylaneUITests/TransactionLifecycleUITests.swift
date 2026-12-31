import XCTest

@MainActor
final class TransactionLifecycleUITests: XCTestCase {
  func launchDurableApp() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-durable-ledger", UUID().uuidString, "-AppleLanguages", "(en)", "-AppleLocale",
      "en_US",
    ]
    app.launch()
    return app
  }

  func saveDurableDraft(_ app: XCUIApplication) {
    let add = app.buttons["dock.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 10))
    add.tap()
    app.buttons["dock.transaction"].tap()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 5))
    amount.tap()
    amount.typeText("48200")
    XCTAssertEqual(amount.value as? String, "48.200")
    let hideKeyboard = app.buttons["entry.keyboard.hide"]
    XCTAssertTrue(hideKeyboard.waitForExistence(timeout: 5))
    hideKeyboard.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    let primary = app.buttons["entry.primaryAction"]
    reveal(primary, in: app)
    primary.tap()
    let savedDraft = app.staticTexts["entry.draft.saved"]
    XCTAssertTrue(savedDraft.waitForExistence(timeout: 5))
    XCTAssertEqual(savedDraft.label, "Test draft saved on this device")
  }

  func completeDraftAfterRelaunch(_ app: XCUIApplication) {
    app.buttons["navigation.transactions"].tap()
    let draft = app.buttons.matching(
      NSPredicate(
        format: "identifier BEGINSWITH 'transactions.draft.'")
    ).firstMatch
    XCTAssertTrue(draft.waitForExistence(timeout: 5))
    draft.tap()
    let amount = app.textFields["entry.amount"]
    XCTAssertEqual(amount.value as? String, "48.200")
    let direction = app.buttons["entry.direction"]
    reveal(direction, in: app)
    direction.tap()
    app.buttons["entry.direction.choice.outflow"].tap()
    let meaning = app.buttons["entry.meaning"]
    reveal(meaning, in: app)
    meaning.tap()
    let expense = app.buttons["entry.meaning.choice.expense"]
    XCTAssertTrue(expense.waitForExistence(timeout: 5))
    expense.tap()
    let primary = app.buttons["entry.primaryAction"]
    reveal(primary, in: app)
    primary.tap()
    let accept = app.buttons["entry.save"]
    XCTAssertTrue(accept.waitForExistence(timeout: 5))
    accept.tap()
    app.buttons["entry.cancel"].tap()
    XCTAssertFalse(draft.exists)
  }

  func editAndDeleteRecordedTransaction(_ app: XCUIApplication) {
    let record = app.buttons.matching(
      NSPredicate(
        format: "identifier BEGINSWITH 'transactions.recorded.'")
    ).firstMatch
    XCTAssertTrue(record.waitForExistence(timeout: 5))
    record.tap()
    let actions = app.buttons["transactions.recorded.actions"]
    XCTAssertTrue(actions.waitForExistence(timeout: 5))
    actions.tap()
    app.buttons["transactions.recorded.edit"].tap()
    let amount = app.textFields["entry.amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 5))
    amount.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    XCTAssertFalse(
      app.buttons["Choose photo"].exists, "Recorded corrections must not offer photo OCR")
    app.buttons["entry.cancel"].tap()
    XCTAssertTrue(actions.waitForExistence(timeout: 5))
    actions.tap()
    app.buttons["transactions.recorded.delete"].tap()
    let delete = app.buttons.matching(identifier: "transactions.recorded.delete.confirm").firstMatch
    XCTAssertTrue(delete.waitForExistence(timeout: 5))
    delete.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["transactions.content"].waitForExistence(timeout: 5))
    XCTAssertFalse(record.exists)
  }

  func reveal(_ element: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<6 where !element.isHittable { app.swipeUp() }
    XCTAssertTrue(element.isHittable, element.identifier)
  }
}
