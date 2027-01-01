import Vision
import XCTest

@MainActor
final class ManualEntryUITests: XCTestCase {

  override func setUpWithError() throws {
    continueAfterFailure = false
    MainActor.assumeIsolated {
      XCUIDevice.shared.orientation = .portrait
    }
  }

  func ensureDisclosureExpanded(
    _ disclosure: XCUIElement, app: XCUIApplication, file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let account = app.textFields["entry.account"]
    // If account is already materialized, disclosure is expanded.
    if account.exists { return }
    // Scan form to materialize lazy children if already expanded but offscreen.
    for _ in 0..<4 { app.swipeUp() }
    if account.exists { return }
    for _ in 0..<8 { app.swipeDown() }
    if account.exists { return }
    // Not found after full scan: known initial state for this synthetic form is collapsed.
    scrollTo(disclosure, app: app)
    disclosure.tap()
    XCTAssertTrue(
      account.waitForExistence(timeout: 5),
      "entry.account should appear after expanding disclosure", file: file, line: line)
  }

  func chooseMeaning(_ rawValue: String, app: XCUIApplication) {
    dismissKeyboardIfPresent(app)
    let meaning = app.buttons["entry.meaning"]
    scrollTo(meaning, app: app)
    meaning.tap()
    let choice = app.buttons["entry.meaning.choice.\(rawValue)"]
    XCTAssertTrue(
      choice.waitForExistence(timeout: 5),
      "Meaning choice \(rawValue) should appear after opening the meaning sheet")
    choice.tap()
  }

  func dismissKeyboardIfPresent(_ app: XCUIApplication) {
    // Typing from the test hides the simulator's keyboard while the field keeps its focus. The next
    // touch brings the keyboard back and moves the button away, so go by the button and try again.
    let hide = app.buttons["entry.keyboard.hide"].firstMatch
    for _ in 0..<3 where hide.exists {
      if hide.isHittable { hide.tap() }
      _ = hide.waitForNonExistence(timeout: 2)
    }
    guard app.keyboards.firstMatch.exists else { return }
    let done = app.toolbars.buttons["Done"].firstMatch
    if done.exists && done.isHittable {
      done.tap()
    } else {
      let returnKey = app.keyboards.buttons["Return"].firstMatch
      if returnKey.exists && returnKey.isHittable { returnKey.tap() }
    }
    if app.keyboards.firstMatch.exists {
      _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 2)
    }
  }

  func assertValue(
    _ id: String, equals expected: String, app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let element = app.descendants(matching: .any)[id].firstMatch
    scrollTo(element, app: app)
    XCTAssertTrue(element.exists, "Missing \(id)", file: file, line: line)
    let value = element.value as? String
    let scoped = element.descendants(matching: .staticText)[expected].exists
    XCTAssertTrue(
      value == expected || scoped,
      "Row \(id) accessibility value=\(String(describing: value)) expected=\(expected)",
      file: file, line: line)
  }

  func assertValueContains(
    _ id: String, _ expected: String, app: XCUIApplication,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let element = app.descendants(matching: .any)[id].firstMatch
    scrollTo(element, app: app)
    XCTAssertTrue(element.exists, "Missing \(id)", file: file, line: line)
    let value = (element.value as? String) ?? ""
    let scoped = element.descendants(matching: .staticText).matching(
      NSPredicate(format: "label CONTAINS[c] %@", expected)
    ).firstMatch.exists
    XCTAssertTrue(
      value.contains(expected) || scoped, "Row \(id) value=\(value) missing \(expected)",
      file: file, line: line)
  }

  func assertValueNotEmpty(
    _ id: String, app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    let element = app.descendants(matching: .any)[id].firstMatch
    scrollTo(element, app: app)
    XCTAssertTrue(element.exists, "Missing \(id)", file: file, line: line)
    let value = ((element.value as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    XCTAssertFalse(
      value.isEmpty || value == "—" || value == "Not provided" || value == "Chưa có",
      "Row \(id) unexpectedly empty: \(value)", file: file, line: line)
  }

  func visibleBox(
    for needle: String, request: VNRecognizeTextRequest, row: CGRect, cellFrame: CGRect,
    cell: XCUIElement
  ) throws -> CGRect {
    for observation in request.results ?? [] {
      guard let text = observation.topCandidates(1).first,
        let range = text.string.range(of: needle),
        let box = try text.boundingBox(for: range)?.boundingBox
      else { continue }
      let rect = CGRect(
        x: row.minX + box.minX * row.width,
        y: row.minY + (1 - box.maxY) * row.height,
        width: box.width * row.width, height: box.height * row.height)
      if cellFrame.contains(rect) { return rect }
    }
    throw NSError(
      domain: "SyntheticAmountLayout", code: 1,
      userInfo: [
        NSLocalizedDescriptionKey: "Could not locate rendered \"\(needle)\" inside \(cell.frame)"
      ])
  }

  func revealRecord(_ record: XCUIElement, app: XCUIApplication) {
    if record.waitForExistence(timeout: 2) { return }
    for _ in 0..<12 where !record.exists { app.swipeUp() }
    XCTAssertTrue(record.waitForExistence(timeout: 2))
  }

  func scrollTo(
    _ element: XCUIElement, app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) {
    if element.isHittable { return }
    // If it exists but is offscreen, nudge gently first (avoid jumping to top and losing position).
    if element.exists {
      for _ in 0..<4 where !element.isHittable { app.swipeUp() }
      if element.isHittable { return }
      for _ in 0..<8 where !element.isHittable { app.swipeDown() }
      if element.isHittable { return }
    }
    // Element not found or still not hittable: scan downward first (avoid sheet-dismiss by not jumping to top).
    for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    if element.isHittable { return }
    for _ in 0..<6 where !element.isHittable { app.swipeDown() }
    if !element.isHittable {
      let frame = element.frame
      let debug = [
        "element=\(element)",
        "exists=\(element.exists)",
        "isHittable=\(element.isHittable)",
        "frame=\(NSCoder.string(for: frame))",
        "appFrame=\(NSCoder.string(for: app.windows.firstMatch.frame))",
      ].joined(separator: "\n")
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "scrollTo-fail-(UUID().uuidString.prefix(6))"
      shot.lifetime = .keepAlways
      add(shot)
      let text = XCTAttachment(string: debug)
      text.name = "scrollTo-debug-(UUID().uuidString.prefix(6))"
      text.lifetime = .keepAlways
      add(text)
    }
    XCTAssertTrue(
      element.isHittable, "Element not hittable after scroll: \(element)", file: file, line: line)
  }

  /// Inspect the rendered row at its own scale, independent of the window size.
  func assertAmountIsInline(in app: XCUIApplication, field: XCUIElement) throws {
    let cell = app.cells.containing(.textField, identifier: "entry.amount").firstMatch
    XCTAssertTrue(cell.exists, "Amount field must belong to a form cell: \(app.debugDescription)")
    guard cell.exists else { return }
    let screenshot = cell.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = "inline-amount-geometry"
    attachment.lifetime = .keepAlways
    add(attachment)
    let image = try XCTUnwrap(screenshot.image.cgImage)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .fast
    request.recognitionLanguages = ["en-US"]
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: image).perform([request])
    let row = cell.frame
    let cellFrame = row.insetBy(dx: -3, dy: -3)
    let label = try visibleBox(
      for: "Amount", request: request, row: row, cellFrame: cellFrame, cell: cell)
    let value = try visibleBox(
      for: "120.000", request: request, row: row, cellFrame: cellFrame, cell: cell)
    let fieldFrame = field.frame.insetBy(dx: -3, dy: -3)
    XCTAssertTrue(
      cellFrame.contains(field.frame), "The editable field must remain inside its form cell")
    XCTAssertTrue(
      fieldFrame.contains(value), "The full entered value must be visible inside its text field")
    XCTAssertLessThanOrEqual(
      label.maxX, field.frame.minX + 3, "The label must not overlap the editable field")
    XCTAssertLessThan(label.maxX, value.minX, "The label and displayed amount must not overlap")
    let overlap = min(label.maxY, value.maxY) - max(label.minY, value.minY)
    XCTAssertGreaterThan(
      overlap, min(label.height, value.height) * 0.4,
      "The label and displayed amount must occupy the same row")
    print(
      "Synthetic amount geometry: cell=\(cell.frame), field=\(field.frame), label=\(label), "
        + "value=\(value)"
    )
  }
}
