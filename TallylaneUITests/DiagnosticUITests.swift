import XCTest

@MainActor
final class DiagnosticUITests: XCTestCase {
  func testDiagnoseHitPointCoverage() {
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    app.buttons["work.row.automations.rent-draft"].tap()
    let open = app.buttons["chat.automation.open"]
    _ = open.waitForExistence(timeout: 5)
    if !open.isHittable { app.swipeUp() }
    open.tap()
    let sample = app.buttons["chat.automation.samplePrompt"]
    _ = sample.waitForExistence(timeout: 5)
    let f = sample.frame
    let center = CGPoint(x: f.midX, y: f.midY)
    for e in app.descendants(matching: .any).allElementsBoundByIndex where e.frame.contains(center)
    {
      print("DIAG over: type=\(e.elementType.rawValue) id=\(e.identifier) frame=\(e.frame)")
    }
    sample.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
    print(
      "DIAG top-edge reply=\(app.staticTexts["chat.automation.reply"].waitForExistence(timeout: 3))"
    )
  }
}
