import UIKit
import XCTest

extension QAScreenshotTests {

  func testCapturePages() {
    let app = launchCaptureApp()
    XCTAssertTrue(
      app.descendants(matching: .any)["overview.content"].waitForExistence(timeout: 15))
    captureAttachment("overview")
    app.openWork()
    XCTAssertTrue(app.descendants(matching: .any)["work.content"].waitForExistence(timeout: 8))
    captureAttachment("work")
    captureWorkAndInbox(app)
    captureAgentAndSearch(app)
    captureSecondaryPages(app)
  }

  func launchCaptureApp() -> XCUIApplication {
    let app = XCUIApplication()
    var launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-appearance", ProcessInfo.processInfo.environment["QA_APPEARANCE"] ?? "dark",
      "-prototype-scenario", "samples",
    ]
    if let contentSize = ProcessInfo.processInfo.environment["QA_CONTENT_SIZE"] {
      launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
    }
    app.launchArguments = launchArguments
    app.launch()
    applyOrientation()
    return app
  }

  func captureWorkAndInbox(_ app: XCUIApplication) {
    let workRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'work.row.'"))
    let workRow = isPad && workRows.count > 1 ? workRows.element(boundBy: 1) : workRows.firstMatch
    XCTAssertTrue(workRow.waitForExistence(timeout: 8))
    workRow.tap()
    let workDetail = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH 'work.detail.'")).firstMatch
    XCTAssertTrue(workDetail.waitForExistence(timeout: 8))
    captureAttachment("work-detail")
    if !isPad { goBack(in: app) }
    XCTAssertTrue(tapIdentifier("navigation.inbox", in: app))
    XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
    captureAttachment("inbox")
    let inboxRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inbox.row.'"))
    let inboxRow =
      isPad && inboxRows.count > 1 ? inboxRows.element(boundBy: 1) : inboxRows.firstMatch
    XCTAssertTrue(inboxRow.waitForExistence(timeout: 8))
    inboxRow.tap()
    let inboxDetail = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH 'inbox.detail.'")).firstMatch
    XCTAssertTrue(inboxDetail.waitForExistence(timeout: 8))
    captureAttachment("inbox-detail")
    if !isPad { goBack(in: app) }
  }

  func captureAgentAndSearch(_ app: XCUIApplication) {
    if isPad && !app.buttons["chat.open"].isHittable {
      _ = tapIdentifier("navigation.chat", in: app)
    } else {
      app.openMainAgent()
    }
    XCTAssertTrue(app.descendants(matching: .any)["chat.content"].waitForExistence(timeout: 8))
    captureAttachment("agent")
    app.closeAgent()
    app.openSearch()
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].waitForExistence(timeout: 8))
    captureAttachment("search")
    if !isPad { app.buttons["search.exit"].tap() }
  }

  func captureSecondaryPages(_ app: XCUIApplication) {
    openSecondary("transactions", in: app)
    XCTAssertTrue(
      app.descendants(matching: .any)["transactions.content"].waitForExistence(timeout: 8))
    captureAttachment("transactions")
    openSecondary("settings", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["settings.content"].waitForExistence(timeout: 8))
    captureAttachment("settings")
    openSecondary("sync", in: app)
    XCTAssertTrue(app.descendants(matching: .any)["sync.content"].waitForExistence(timeout: 8))
    captureAttachment("sync")
    guard !isPad else { return }
    app.openDocuments()
    XCTAssertTrue(app.buttons["document.library.add"].waitForExistence(timeout: 8))
    captureAttachment("documents")
    app.buttons["dock.add"].tap()
    XCTAssertTrue(app.buttons["dock.transaction"].waitForExistence(timeout: 5))
    captureAttachment("add")
  }

  func testSearchOpensMatchingWorkAndTransaction() throws {
    let app = launchSearchApp()
    let field = openFocusedSearch(app)
    field.tap()
    field.typeText("thue")
    openSearchedWorkAndReturn(app, field: field)
    openSearchedTransactionAndReturn(app, field: field)
    clearSearchAndShowNoResults(app, field: field)
  }

  func launchSearchApp() -> XCUIApplication {
    XCUIDevice.shared.orientation = isPad ? .landscapeLeft : .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples",
    ]
    app.launch()
    if !isPad { app.buttons["navigation.inbox"].tap() }
    return app
  }

  func openFocusedSearch(_ app: XCUIApplication) -> XCUIElement {
    app.openSearch()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(field.isHittable)
    XCTAssertTrue(
      app.keyboards.firstMatch.waitForExistence(timeout: 5), "Search should focus on entry")
    XCTAssertTrue(app.descendants(matching: .any)["search.content"].exists)
    if !isPad {
      // Search is a screen of its own: the field stays at the top and the bar makes room.
      XCTAssertGreaterThanOrEqual(field.frame.minY, app.buttons["search.exit"].frame.maxY)
      XCTAssertLessThan(field.frame.maxY, app.frame.midY)
      XCTAssertFalse(app.buttons["dock.add"].exists)
    }
    return field
  }

  func openSearchedWorkAndReturn(_ app: XCUIApplication, field: XCUIElement) {
    let work = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'search.row.work.'"))
      .firstMatch
    XCTAssertTrue(work.waitForExistence(timeout: 8))
    if isPad {
      let resultsList = app.collectionViews["search.content"]
      XCTAssertTrue(resultsList.waitForExistence(timeout: 5))
      XCTAssertGreaterThan(resultsList.frame.width, app.frame.width * 0.55)
    }
    captureAttachment(isPad ? "ipad-search-typing" : "iphone-search-typing")
    let workID = work.identifier.replacingOccurrences(of: "search.row.work.", with: "")
    work.tap()
    XCTAssertTrue(
      app.descendants(matching: .any)["work.detail.\(workID)"].waitForExistence(timeout: 8),
      "Opened Work detail should match the searched row")
    let back = app.buttons["BackButton"].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: 8))
    back.tap()
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(
      (field.value as? String)?.hasPrefix("thue") == true,
      "Search query should survive opening Work, got \(String(describing: field.value))")
    XCTAssertFalse(app.keyboards.firstMatch.exists)
    captureAttachment(isPad ? "ipad-search-results" : "iphone-search-results")
  }

  func openSearchedTransactionAndReturn(_ app: XCUIApplication, field: XCUIElement) {
    let transaction = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'search.row.transaction.'")
    ).firstMatch
    XCTAssertTrue(transaction.waitForExistence(timeout: 8))
    let sourceID = transaction.identifier.replacingOccurrences(
      of: "search.row.transaction.", with: "")
    transaction.tap()
    XCTAssertTrue(app.descendants(matching: .any)["source.detail"].waitForExistence(timeout: 8))
    XCTAssertTrue(
      app.staticTexts["source.detail.title.\(sourceID)"].waitForExistence(timeout: 8),
      "Opened transaction detail should match the searched row")
    let searchBack = app.navigationBars.buttons["Tìm kiếm"].firstMatch
    if searchBack.exists {
      searchBack.tap()
    } else {
      goBack(in: app)
    }
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(
      (field.value as? String)?.hasPrefix("thue") == true,
      "Search query should survive opening a transaction, got \(String(describing: field.value))")
  }

  func clearSearchAndShowNoResults(_ app: XCUIApplication, field: XCUIElement) {
    app.buttons["search.clear"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["search.ready"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    field.typeText("zzzz")
    XCTAssertTrue(app.descendants(matching: .any)["search.no-results"].waitForExistence(timeout: 5))
    if !isPad {
      app.buttons["search.exit"].tap()
      XCTAssertTrue(app.descendants(matching: .any)["inbox.content"].waitForExistence(timeout: 8))
      XCTAssertFalse(app.keyboards.firstMatch.exists)
    }
  }

  func testIPadPortraitSearchKeepsSidebarBesideResults() throws {
    guard isPad else { throw XCTSkip("iPad sidebar") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN"]
    app.launch()
    let inbox = app.buttons["navigation.inbox"]
    XCTAssertTrue(inbox.waitForExistence(timeout: 10))
    app.openSearch()
    let field = app.textFields["search.field"]
    XCTAssertTrue(field.waitForExistence(timeout: 8))
    XCTAssertTrue(inbox.isHittable)
    XCTAssertLessThan(inbox.frame.maxX, field.frame.minX)
    field.tap()
    field.typeText("thue")
    let work = app.buttons["search.row.work.rent-draft"]
    XCTAssertTrue(work.waitForExistence(timeout: 5))
    XCTAssertLessThan(inbox.frame.maxX, work.frame.midX)
    captureAttachment("ipad-portrait-search")
  }

  func testPhoneTransactionDetailReturnsToSelectedDockPage() throws {
    guard !isPad else { throw XCTSkip("iPhone dock") }
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    app.launchArguments = [
      "-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN",
      "-prototype-scenario", "samples", "-prototype-appearance", "light",
    ]
    app.launch()
    let transactions = app.buttons["navigation.transactions"]
    XCTAssertTrue(transactions.waitForExistence(timeout: 8))
    transactions.tap()
    let row = app.buttons["transactions.row.rent-oct"]
    XCTAssertTrue(row.waitForExistence(timeout: 8))
    XCTAssertTrue(transactions.isSelected)
    captureAttachment("iphone-transactions")
    row.tap()
    let detail = app.staticTexts["source.detail.title.rent-oct"]
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    for id in ["source.import", "source.category", "source.labels"] {
      XCTAssertTrue(app.descendants(matching: .any)[id].exists, id)
    }
    XCTAssertFalse(app.buttons["source.close"].exists)
    captureAttachment("iphone-transaction-source")
    // The detail is a pushed page: the Back button and the edge swipe both return to the list.
    app.buttons["BackButton"].firstMatch.tap()
    XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
    XCTAssertTrue(transactions.isSelected)
    XCTAssertTrue(row.isHittable)
    row.tap()
    XCTAssertTrue(detail.waitForExistence(timeout: 5))
    app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
    XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
    XCTAssertTrue(transactions.isSelected)
    XCTAssertTrue(row.isHittable)
  }
}
