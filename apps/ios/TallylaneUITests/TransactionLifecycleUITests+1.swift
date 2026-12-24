import XCTest

extension TransactionLifecycleUITests {
  func testDurableDraftCanBeCompletedAfterRelaunchAndDeletedFromDetail() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else {
      throw XCTSkip("Uses the compact dock.")
    }
    continueAfterFailure = false
    let app = launchDurableApp()
    saveDurableDraft(app)
    app.terminate()
    app.launch()
    completeDraftAfterRelaunch(app)
    editAndDeleteRecordedTransaction(app)
  }
}
