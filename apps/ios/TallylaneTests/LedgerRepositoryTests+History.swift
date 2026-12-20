#if canImport(Tallylane)
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension LedgerRepositoryTests {
    func testVersionOverflowDoesNotChangeValueOrAppendRevision() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 10))
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(connection, "UPDATE records SET version = 9223372036854775807", nil, nil, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: .max, value: sample(amount: 99), origin: "manual",
          at: Date(timeIntervalSince1970: 1))
      ) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
      XCTAssertEqual(try store.current(id: id)?.value, sample(amount: 10))
      XCTAssertEqual(try store.current(id: id)?.version, .max)
      XCTAssertTrue(try store.history(id: id).isEmpty)
    }

    func testErasedHistoricalCitationDoesNotImplySnapshotExists() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 1))
      try store.update(
        id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleRetained)
      try store.eraseHistory(id: id, target: .active(expectedVersion: 2))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleUnavailable)
      XCTAssertEqual(try store.citationStatus(id: id, version: 2), .current)
      XCTAssertEqual(try store.citationStatus(id: id, version: 0), .missing)
      XCTAssertTrue(try store.history(id: id).isEmpty)
      try store.update(
        id: id, expectedVersion: 2, value: sample(amount: 3), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleUnavailable)
      XCTAssertEqual(try store.citationStatus(id: id, version: 2), .staleRetained)
    }

    func testHistoryErasureRejectsStaleActiveAndDeletedTargets() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let first = try LedgerRepository(url: url)
      let second = try LedgerRepository(url: url)
      let id = UUID()
      try first.create(id: id, value: sample(amount: 1))
      try first.update(
        id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      let oldVersion = try XCTUnwrap(second.current(id: id)?.version)
      try first.update(
        id: id, expectedVersion: 2, value: sample(amount: 3), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertThrowsError(
        try second.eraseHistory(id: id, target: .active(expectedVersion: oldVersion))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertThrowsError(try second.eraseHistory(id: id, target: .deleted)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try first.history(id: id).count, 2)
      try first.delete(id: id, expectedVersion: 3, removeHistory: false)
      XCTAssertThrowsError(try second.eraseHistory(id: id, target: .active(expectedVersion: 3))) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try first.history(id: id).count, 2)
      try second.eraseHistory(id: id, target: .deleted)
      XCTAssertTrue(try first.history(id: id).isEmpty)
    }

    func testDistinctIdenticalAndPartialEntriesAndOverflow() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      try store.create(id: UUID(), value: sample(amount: 10))
      try store.create(id: UUID(), value: sample(amount: 10))
      try store.create(id: UUID(), value: sample(amount: 5, code: "USD"))
      try store.create(id: UUID(), value: sample(amount: 20, confirmed: false))
      try store.create(id: UUID(), value: sample(amount: 50, meaning: .internalTransfer))
      XCTAssertEqual(try store.totals(), ["VND": 20, "USD": 5])
      try store.create(id: UUID(), value: sample(amount: .max))
      XCTAssertThrowsError(try store.totals()) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
      XCTAssertThrowsError(try store.create(id: UUID(), value: sample(amount: -1)))
      XCTAssertThrowsError(try store.create(id: UUID(), value: sample(amount: 1, code: "ZZZ")))
    }

    func testFutureSchemaIsRejectedWithoutDestroyingData() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection,
          "CREATE TABLE sentinel (value TEXT); INSERT INTO sentinel VALUES ('synthetic'); "
            + "PRAGMA user_version = 42",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      connection = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(connection, "SELECT value FROM sentinel", -1, &statement, nil), SQLITE_OK
      )
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(String(cString: try XCTUnwrap(sqlite3_column_text(statement, 0))), "synthetic")
      sqlite3_finalize(statement)
      sqlite3_close(connection)
    }
  }
#endif
