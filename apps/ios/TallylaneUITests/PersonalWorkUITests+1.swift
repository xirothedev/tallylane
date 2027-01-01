import XCTest

extension PersonalWorkUITests {

  func testCreatesDocumentFromTaskAndKeepsLinkAfterRelaunch() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp()
    try createTask(in: app)
    try openTask(in: app)
    let add = app.buttons["task.documents.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 8))
    add.tap()
    app.buttons["Create Document"].firstMatch.tap()
    let personal = app.buttons["document.location.personal"]
    XCTAssertTrue(personal.waitForExistence(timeout: 5))
    personal.tap()
    let title = app.textFields["document.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("December planning notes")
    capture("iphone-document-editor")
    app.buttons["document.editor.save"].tap()
    let link = app.buttons.containing(.staticText, identifier: "December planning notes").firstMatch
    XCTAssertTrue(link.waitForExistence(timeout: 8))
    app.terminate()
    app.launch()
    app.openWork()
    try openTask(in: app)
    XCTAssertTrue(link.waitForExistence(timeout: 8))
    link.tap()
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 5))
    let leadingEdge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.004, dy: 0.45))
    leadingEdge.press(
      forDuration: 0.06,
      thenDragTo: app.coordinate(
        withNormalizedOffset: CGVector(dx: 0.82, dy: 0.45)))
    XCTAssertTrue(add.waitForExistence(timeout: 5))

  }

  func testDirtyTaskSwipeAndCancelOfferKeepEditingAndDiscard() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp()
    openTaskComposer(in: app)
    let title = app.textFields["task.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    dragSheet(in: app)
    XCTAssertTrue(title.waitForNonExistence(timeout: 5), app.debugDescription)

    openTaskComposer(in: app)
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Keep this draft")
    let hide = app.buttons["Hide Keyboard"].firstMatch
    XCTAssertTrue(hide.waitForExistence(timeout: 3))
    hide.tap()
    // Typing from the test hides the simulator's keyboard, and the first touch brings it back, which
    // moves the button away from that touch.
    if !app.keyboards.firstMatch.waitForNonExistence(timeout: 2) { hide.tap() }
    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    app.buttons["composer.cancel"].tap()
    let keep = app.buttons["Keep Editing"].firstMatch
    XCTAssertTrue(keep.waitForExistence(timeout: 5), app.debugDescription)
    keep.tap()
    dragSheet(in: app)
    XCTAssertTrue(keep.waitForExistence(timeout: 5), app.debugDescription)
    keep.tap()
    XCTAssertEqual(title.value as? String, "Keep this draft")
    app.buttons["composer.cancel"].tap()
    let discard = app.buttons["Discard Changes"].firstMatch
    XCTAssertTrue(discard.waitForExistence(timeout: 5), app.debugDescription)
    discard.tap()
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  func testProjectDocumentSearchEditAndPreserveDocumentAfterProjectDeletion() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp()
    app.openDocuments()
    tap(app.buttons["document.library.add"])
    tap(app.buttons["project.library.create"])
    let projectTitle = app.textFields["project.editor.title"]
    tap(projectTitle)
    projectTitle.typeText("Expense review")
    tap(app.buttons["project.editor.save"])
    let project = app.buttons.containing(.staticText, identifier: "Expense review").firstMatch
    tap(project)
    capture("iphone-project-detail")
    tap(app.buttons["project.document.create"])
    let documentTitle = app.textFields["document.editor.title"]
    tap(documentTitle)
    documentTitle.typeText("Statement checklist")
    let body = app.textViews["document.editor.body"]
    tap(body)
    body.typeText("Review the posted amount")
    capture("iphone-document-composer-tools")
    tap(app.buttons["document.editor.save"])
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 8))
    capture("iphone-document-detail")
    tap(app.buttons["document.detail.actions"])
    tap(app.buttons["document.detail.edit"])
    XCTAssertTrue(body.waitForExistence(timeout: 8))
    body.coordinate(withNormalizedOffset: CGVector(dx: 0.015, dy: 0.08)).tap()
    body.typeText("Monthly ")
    XCTAssertEqual(body.value as? String, "Monthly Review the posted amount")
    tap(app.buttons["document.editor.save"])
    XCTAssertTrue(app.staticTexts["Monthly Review the posted amount"].waitForExistence(timeout: 8))
    goBack(in: app)
    tap(app.buttons["project.actions"])
    tap(app.buttons["project.delete"])
    tap(app.buttons.matching(identifier: "project.delete.confirm").firstMatch)
    let result = searchDocuments(app, query: "Statement checklist")
    XCTAssertTrue(result.waitForExistence(timeout: 8))
    let search = app.searchFields.firstMatch
    XCTAssertLessThan(
      search.frame.maxY, result.frame.minY,
      "The Documents search field must stay above the results and clear of the dock.")
    capture("iphone-documents-search")
    tap(result)
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 8))
  }

  func searchDocuments(_ app: XCUIApplication, query: String) -> XCUIElement {
    let search = app.searchFields.firstMatch
    tap(search)
    search.typeText(query)
    return app.buttons.containing(.staticText, identifier: query).firstMatch
  }
}
