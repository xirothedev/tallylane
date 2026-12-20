#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class LocalDiagnosticsTests: XCTestCase {
    func testDisabledByDefaultAndDisablingDropsSessionCounts() throws {
      let domain = "tallylane.diagnostics.test.\(UUID().uuidString)"
      let preferences = try XCTUnwrap(UserDefaults(suiteName: domain))
      defer { preferences.removePersistentDomain(forName: domain) }
      let diagnostics = LocalDiagnostics(preferences: preferences)
      XCTAssertFalse(diagnostics.isEnabled)
      diagnostics.record(.taskCreated)
      XCTAssertTrue(diagnostics.counts.isEmpty)

      diagnostics.setEnabled(true)
      diagnostics.record(.taskCreated)
      diagnostics.record(.taskCreated)
      diagnostics.record(.destinationShown(.transactions))
      XCTAssertEqual(diagnostics.counts, [.taskCreated: 2, .destinationShown(.transactions): 1])
      let reopened = LocalDiagnostics(preferences: preferences)
      XCTAssertTrue(reopened.isEnabled)
      XCTAssertTrue(reopened.counts.isEmpty)
      XCTAssertEqual(preferences.persistentDomain(forName: domain)?.count, 1)

      diagnostics.setEnabled(false)
      diagnostics.record(.captureListFailed)
      XCTAssertTrue(diagnostics.counts.isEmpty)
      XCTAssertFalse(LocalDiagnostics(preferences: preferences).isEnabled)
    }
  }
#endif
