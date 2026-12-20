#if DEBUG
  import Foundation
  import GRDB
  @testable import TallylaneDeviceProbe
  import XCTest

  @MainActor
  final class ProbeSubmissionLedgerTests: XCTestCase {
    func testClaimSurvivesReopenAndCannotBeReused() throws {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-submit-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      let id = UUID()
      do {
        let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(path: path), create: true)
        XCTAssertNil(try ledger.claimedID())
        XCTAssertTrue(try ledger.claim(id))
      }
      let reopened = try ProbeSubmissionLedger(queue: DatabaseQueue(path: path), create: false)
      XCTAssertEqual(try reopened.claimedID(), id)
      XCTAssertFalse(try reopened.claim(id))
      XCTAssertFalse(try reopened.claim(UUID()))
      XCTAssertEqual(try reopened.claimedID(), id)
    }

    func testCompetingConnectionsClaimAtMostOnce() async throws {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-submit-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      var config = Configuration()
      config.busyMode = .timeout(2)
      let first = try ProbeSubmissionLedger(
        queue: DatabaseQueue(path: path, configuration: config), create: true)
      let second = try ProbeSubmissionLedger(
        queue: DatabaseQueue(path: path, configuration: config), create: false)
      let ids = (0..<20).map { _ in UUID() }
      let results = try await withThrowingTaskGroup(of: Bool.self) { group in
        for (index, id) in ids.enumerated() {
          let ledger = index.isMultiple(of: 2) ? first : second
          group.addTask { try ledger.claim(id) }
        }
        var values: [Bool] = []
        for try await value in group { values.append(value) }
        return values
      }
      XCTAssertEqual(results.filter { $0 }.count, 1)
      let saved = try XCTUnwrap(first.claimedID())
      XCTAssertTrue(ids.contains(saved))
      XCTAssertEqual(try second.claimedID(), saved)
    }

    func testUnknownDatabaseIsRejectedWithoutChangingItsTable() throws {
      let queue = try DatabaseQueue()
      try queue.write { connection in
        try connection.execute(sql: "CREATE TABLE unrelated (value INTEGER)")
      }
      XCTAssertThrowsError(try ProbeSubmissionLedger(queue: queue, create: true))
      XCTAssertThrowsError(try ProbeSubmissionLedger(queue: queue, create: false))
      let name = try queue.read { connection in
        try String.fetchOne(
          connection, sql: "SELECT name FROM sqlite_master WHERE name = 'unrelated'")
      }
      XCTAssertEqual(name, "unrelated")
    }
  }
#endif
