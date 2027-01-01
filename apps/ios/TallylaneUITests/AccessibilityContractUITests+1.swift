import XCTest

extension AccessibilityContractUITests {
  func testKeySurfacesExposeLabelsStatesAndHitTargets() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    app.openWork()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 15))
    let hasSidebar = app.buttons["navigation.chat"].exists
    assertNavigationControls(app, hasSidebar: hasSidebar)
    assertWorkSurface(app, hasSidebar: hasSidebar)
    let search = assertInboxAndSearch(app)
    assertAgentAndSettings(app, hasSidebar: hasSidebar, field: search.field, result: search.result)
  }
}
