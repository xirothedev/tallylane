import XCTest

@MainActor final class PersonalWorkUITests: XCTestCase {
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
    let documents = app.buttons["menu.documents"]
    tap(app.buttons["navigation.more"])
    tap(documents)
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
    let search = app.searchFields.firstMatch
    tap(search)
    search.typeText("Statement checklist")
    let result = app.buttons.containing(.staticText, identifier: "Statement checklist").firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 8))
    XCTAssertLessThan(
      search.frame.maxY, result.frame.minY,
      "The Documents search field must stay above the results and clear of the dock.")
    capture("iphone-documents-search")
    tap(result)
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 8))
  }

  func testProjectTaskOpensItsOriginalInboxItem() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp(scenario: "samples")
    tap(app.buttons["navigation.inbox"])
    tap(app.buttons["inbox.row.task-check"])
    tap(app.buttons["inbox.work.task-check"])
    tap(app.buttons["task.actions"])
    tap(app.buttons["task.edit"])
    let projectChoice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Project"))
      .firstMatch
    tap(projectChoice)
    tap(app.buttons["Create Project"])
    let name = app.textFields["project.editor.title"]
    tap(name)
    name.typeText("QA inbox project")
    tap(app.buttons["project.editor.save"])
    tap(app.buttons["task.editor.save"])
    tap(app.buttons["navigation.more"])
    tap(app.buttons["menu.documents"])
    tap(app.buttons.containing(.staticText, identifier: "QA inbox project").firstMatch)
    tap(
      app.buttons.containing(.staticText, identifier: "Review an unclear expense source").firstMatch
    )
    let original = app.buttons["View the original Inbox item"]
    for _ in 0..<4 where !original.isHittable { app.swipeUp() }
    tap(original)
    XCTAssertTrue(
      app.descendants(matching: .any)["inbox.detail.task-check"].waitForExistence(timeout: 5),
      "The original Inbox item should open from a Project Task")
  }

  func testDeletingTaskReportsWhenLocalStorageCannotSave() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-personal-work-unavailable", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    let task = app.buttons["work.row.tasks.check-source"]
    XCTAssertTrue(task.waitForExistence(timeout: 8))
    for _ in 0..<4 where !task.isHittable { app.swipeUp() }
    tap(task)
    tap(app.buttons["task.actions"])
    tap(app.buttons["task.delete"])
    tap(app.buttons.matching(identifier: "task.delete.confirm").firstMatch)
    let error = app.alerts["Couldn’t Complete Action"]
    XCTAssertTrue(
      error.waitForExistence(timeout: 5), "A failed deletion must report a local storage error")
    XCTAssertTrue(error.staticTexts["Could not save changes. Try again."].exists)
    tap(error.buttons.firstMatch)
    XCTAssertTrue(app.descendants(matching: .any)["work.detail.check-source"].exists)
  }

  func testCreatesDocumentFromSearchableProjectPopup() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchApp()
    tap(app.buttons["navigation.more"])
    tap(app.buttons["menu.documents"])
    tap(app.buttons["document.library.add"])
    tap(app.buttons["project.library.create"])

    let title = app.textFields["project.editor.title"]
    tap(title)
    title.typeText("Quarterly review")
    tap(app.buttons["project.icon.calendar"])
    tap(app.buttons["project.tint.violet"])
    capture("iphone-project-appearance")
    tap(app.buttons["project.editor.save"])

    tap(app.buttons["document.library.add"])
    tap(app.buttons["document.library.create"])
    let search = app.textFields["document.picker.search"]
    XCTAssertTrue(search.waitForExistence(timeout: 8))
    tap(app.buttons["document.picker.close"])
    XCTAssertTrue(search.waitForNonExistence(timeout: 5))

    tap(app.buttons["dock.add"])
    tap(app.buttons["dock.document.create"])
    XCTAssertTrue(search.waitForExistence(timeout: 8))
    capture("iphone-document-destination-popup")
    tap(search)
    search.typeText("Quarterly")
    XCTAssertTrue(app.buttons["document.location.personal"].waitForNonExistence(timeout: 5))
    let project = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'document.location.project.'")
    )
    .containing(.staticText, identifier: "Quarterly review").firstMatch
    tap(project)
    let documentTitle = app.textFields["document.editor.title"]
    tap(documentTitle)
    documentTitle.typeText("Planning")
    tap(app.buttons["document.editor.save"])
    XCTAssertTrue(app.staticTexts["document.detail.title"].waitForExistence(timeout: 8))
    XCTAssertTrue(
      app.buttons.containing(.staticText, identifier: "Quarterly review").firstMatch.exists)

    tap(app.buttons["navigation.work"])
    try createTask(in: app)
    try openTask(in: app)
    tap(app.buttons["task.documents.add"])
    tap(app.buttons["Link Document"].firstMatch)
    XCTAssertTrue(search.waitForExistence(timeout: 8))
    tap(search)
    search.typeText("Quarterly")
    let link = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'document.link.result.'")
    ).firstMatch
    tap(link)
    XCTAssertTrue(
      app.buttons.containing(.staticText, identifier: "Planning").firstMatch.waitForExistence(
        timeout: 8))
  }

  private func capture(_ name: String) {
    let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    screenshot.name = name
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  private func tap(_ element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 8), element.identifier)
    element.tap()
  }

  private func goBack(in app: XCUIApplication) {
    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.004, dy: 0.45))
    let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.45))
    start.press(forDuration: 0.06, thenDragTo: end)
  }

  private func dragSheet(in app: XCUIApplication) {
    let bar = app.navigationBars.containing(.button, identifier: "composer.cancel").firstMatch
    XCTAssertTrue(bar.exists)
    let grip = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0))
      .withOffset(CGVector(dx: 0, dy: -7))
    let lower = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.76))
    grip.press(forDuration: 0.04, thenDragTo: lower, withVelocity: .fast, thenHoldForDuration: 0)
  }

  private func launchApp(scenario: String = "empty") -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = [
      "-prototype-scenario", scenario, "-personal-work-test-store", UUID().uuidString,
      "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
    ]
    app.launch()
    return app
  }

  private func createTask(in app: XCUIApplication) throws {
    openTaskComposer(in: app)
    let title = app.textFields["task.editor.title"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    title.tap()
    title.typeText("Review paid invoices")
    app.buttons["task.editor.save"].tap()
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
  }

  private func openTaskComposer(in app: XCUIApplication) {
    let add = app.buttons["dock.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 8))
    add.tap()
    app.buttons["dock.task.create"].tap()
  }

  private func openTask(in app: XCUIApplication) throws {
    let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.tasks.'"))
      .containing(.staticText, identifier: "Review paid invoices").firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 8))
    row.tap()
  }
}
