import XCTest

extension XCUIElement {
  func tapIfPresent() {
    if exists && isHittable { tap() }
  }

  func clearAndType(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
    if !exists { tap() }
    let current = fieldText()
    if !isEmptyFieldValue(current) {
      replaceExistingFieldText(text, file: file, line: line)
      return
    }
    typeIntoEmptyField(text, file: file, line: line)
  }

  func isEmptyFieldValue(_ candidate: String) -> Bool {
    if candidate.isEmpty { return true }
    let placeholder = placeholderValue ?? ""
    return !placeholder.isEmpty && candidate == placeholder
  }

  func fieldText() -> String { (value as? String) ?? "" }

  func selectAllFieldText() {
    tap()
    press(forDuration: 1.0)
    let app = XCUIApplication()
    let selectAll = app.menuItems["Select All"]
    let selectAllVi = app.menuItems["Chọn tất cả"]
    if selectAll.waitForExistence(timeout: 1.5) {
      selectAll.tap()
    } else if selectAllVi.exists {
      selectAllVi.tap()
    } else {
      tap(withNumberOfTaps: 3, numberOfTouches: 1)
      if selectAll.waitForExistence(timeout: 0.5) {
        selectAll.tap()
      } else if selectAllVi.exists {
        selectAllVi.tap()
      }
    }
  }

  func recoverFieldSelection() {
    tap()
    press(forDuration: 1.0)
    let app = XCUIApplication()
    let selectAll = app.menuItems["Select All"]
    let selectAllVi = app.menuItems["Chọn tất cả"]
    if selectAll.waitForExistence(timeout: 1.0) {
      selectAll.tap()
    } else if selectAllVi.exists {
      selectAllVi.tap()
    } else {
      tap(withNumberOfTaps: 3, numberOfTouches: 1)
    }
  }

  func deleteRemainingFieldText() {
    let remaining = fieldText().count
    if remaining > 0 {
      typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: remaining + 2))
    }
  }

  func clearSelectedFieldText(file: StaticString, line: UInt) {
    typeText(XCUIKeyboardKey.delete.rawValue)
    if !isEmptyFieldValue(fieldText()) {
      deleteRemainingFieldText()
    }
    XCTAssertTrue(
      isEmptyFieldValue(fieldText()), "Expected field cleared before typing, got: \(fieldText())",
      file: file, line: line)
  }

  func replaceExistingFieldText(_ text: String, file: StaticString, line: UInt) {
    selectAllFieldText()
    if text.isEmpty {
      clearSelectedFieldText(file: file, line: line)
      return
    }
    typeText(text)
    if fieldText() != text {
      recoverFieldSelection()
      typeText(XCUIKeyboardKey.delete.rawValue)
      if !isEmptyFieldValue(fieldText()) {
        deleteRemainingFieldText()
      }
      typeText(text)
    }
    XCTAssertEqual(
      fieldText(), text, "Expected exact replacement after typing, got: \(fieldText())",
      file: file, line: line)
  }

  func typeIntoEmptyField(_ text: String, file: StaticString, line: UInt) {
    if !text.isEmpty {
      tap()
      typeText(text)
      XCTAssertEqual(
        fieldText(), text, "Expected exact replacement after typing, got: \(fieldText())",
        file: file, line: line)
    } else {
      XCTAssertTrue(
        isEmptyFieldValue(fieldText()), "Expected empty value after clear, got: \(fieldText())",
        file: file, line: line)
    }
  }
}
