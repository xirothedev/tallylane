import XCTest

@MainActor
final class DiagnosticUITests: XCTestCase {
  func testDiagnoseMentionPicker() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.buttons["work.row.automations.rent-draft"].tap()
    let open = app.buttons["chat.automation.open"]
    _ = open.waitForExistence(timeout: 5)
    if !open.isHittable { app.swipeUp() }
    open.tap()
    let composer = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
    _ = composer.waitForExistence(timeout: 5)
    composer.tap()
    composer.typeText("@")
    _ = app.buttons["chat.mention.group.inbox"].waitForExistence(timeout: 5)
    app.buttons["chat.mention.group.inbox"].tap()
    let rows = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'chat.mention.inbox.'"))
    _ = rows.firstMatch.waitForExistence(timeout: 5)
    print("DIAG window=\(app.windows.firstMatch.frame) keyboard=\(app.keyboards.firstMatch.frame)")
    print(
      "DIAG scrolls=\(app.scrollViews.allElementsBoundByIndex.map { "\($0.identifier):\($0.frame)" })"
    )
    print(
      "DIAG rows=\(rows.allElementsBoundByIndex.map { "\($0.identifier):\($0.frame):hittable=\($0.isHittable)" })"
    )
  }

  func testDiagnoseDisclosure() {
    let app = XCUIApplication()
    app.launchArguments = [
      "--synthetic-manual-entry", "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
    ]
    app.launch()
    let disclosure = app.descendants(matching: .any)["entry.context.disclosure"].firstMatch
    print(
      "DIAG launch disclosure=\(disclosure.exists) cells=\(app.collectionViews.firstMatch.cells.count)"
    )
    print(
      "DIAG visible ids=\(app.collectionViews.firstMatch.cells.allElementsBoundByIndex.map { $0.identifier.isEmpty ? $0.label.prefix(18).description : $0.identifier })"
    )
    for i in 1...3 {
      app.swipeUp()
      print("DIAG swipe\(i) disclosure=\(disclosure.exists)")
    }
    if disclosure.exists {
      disclosure.tap()
      print(
        "DIAG after tap account=\(app.textFields["entry.account"].exists) source=\(app.textFields["entry.source"].exists)"
      )
    }
  }
}
