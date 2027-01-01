import XCTest

extension PersonalWorkUITests {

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

    try linkPlanningDocumentFromTask(app, search: search)
  }

  func linkPlanningDocumentFromTask(_ app: XCUIApplication, search: XCUIElement) throws {
    tap(app.buttons["navigation.work"])
    try createTask(in: app)
    try openTask(in: app)
    tap(app.buttons["task.documents.add"])
    tap(app.buttons["Link Artifact"].firstMatch)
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
}
