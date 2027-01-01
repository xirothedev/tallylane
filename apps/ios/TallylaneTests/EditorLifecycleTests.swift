import Foundation
import XCTest

@testable import TallylanePrototype

#if canImport(Tallylane)
  @testable import Tallylane
#endif

@MainActor
final class EditorLifecycleTests: XCTestCase {
  func testTaskEditsPreserveOriginAndDeletionRetainsFinding() throws {
    let store = PrototypeStore()
    let id = try XCTUnwrap(store.taskFromInbox("rent-proposal"))
    let original = try XCTUnwrap(store.item(id))
    let dueDate = Date()
    XCTAssertTrue(
      store.editTask(
        original, fields: .init(title: "Follow up", note: "", dueDate: dueDate, status: .inProgress)
      ))
    XCTAssertEqual(store.item(id)?.originInboxID, "rent-proposal")
    XCTAssertEqual(store.item(id)?.dueDate, dueDate)
    XCTAssertEqual(store.item(id)?.status, .inProgress)
    XCTAssertTrue(store.deleteTask(id))
    XCTAssertNotNil(store.inboxItem("rent-proposal"))
    XCTAssertNotEqual(store.taskFromInbox("rent-proposal"), id)
  }

  func testAutomationRequiresExplicitScopeAndRenewedApproval() throws {
    let store = PrototypeStore()
    let id = try XCTUnwrap(
      store.proposeAutomation(
        "Track rent", title: "Rent",
        instructions: "Summarize my rent sources."))
    XCTAssertEqual(store.item(id)?.status, .draft)
    store.approve(id)
    XCTAssertEqual(store.item(id)?.status, .draft)
    var configuration = AutomationConfiguration(
      instructions: "Summarize the sources.",
      timing: .weekly, date: Date())
    XCTAssertTrue(
      store.editAutomation(
        id, title: "Check rent",
        configuration: configuration, sourceIDs: ["rent-oct"]))
    store.approve(id)
    XCTAssertEqual(store.item(id)?.status, .approvedDemo)
    store.mockRun(id)
    XCTAssertNil(store.inboxItem("mock-run-\(id)"))
    XCTAssertEqual(store.automationMessages(id: id).count, 1)
    configuration.actions = [.notifyInbox]
    XCTAssertTrue(
      store.editAutomation(
        id, title: "Check rent",
        configuration: configuration, sourceIDs: ["rent-oct"]))
    XCTAssertEqual(store.item(id)?.status, .awaitingApproval)
    store.mockRun(id)
    XCTAssertNil(store.inboxItem("mock-run-\(id)"))
    store.approve(id)
    store.mockRun(id)
    XCTAssertNotNil(store.inboxItem("mock-run-\(id)"))
  }

  func testAgentRevisionKeepsScheduleSourcesAndActionsAndRequiresApproval() throws {
    let store = PrototypeStore()
    let id = try XCTUnwrap(
      store.proposeAutomation("Track rent", title: "Rent", instructions: "Summarize rent."))
    var configuration = AutomationConfiguration(
      instructions: "Summarize rent.", timing: .weekly, date: Date(),
      actions: [.showInAgent, .notifyInbox])
    XCTAssertTrue(
      store.editAutomation(
        id, title: "Rent", configuration: configuration, sourceIDs: ["rent-oct"]))
    XCTAssertTrue(
      store.reviseAutomationText(
        id, previousTitle: "Rent", previousInstructions: "Summarize rent.",
        title: "Rent review", instructions: "Include changes in rent."))
    configuration.instructions = "Include changes in rent."
    XCTAssertEqual(store.item(id)?.automation, configuration)
    XCTAssertEqual(store.item(id)?.sourceIDs, ["rent-oct"])
    XCTAssertEqual(store.item(id)?.status, .awaitingApproval)
    XCTAssertFalse(
      store.reviseAutomationText(
        id, previousTitle: "Rent", previousInstructions: "Summarize rent.",
        title: "Stale", instructions: "Stale request."))
    store.approve(id)
    XCTAssertEqual(store.item(id)?.status, .approvedDemo)
    XCTAssertFalse(
      store.reviseAutomationText(
        id, previousTitle: "Rent review", previousInstructions: "Include changes in rent.",
        title: "Unreviewed", instructions: "Change after approval."))
  }
}
