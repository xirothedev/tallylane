#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticReviewStoreTests {
    func testDeletingWithoutRemovingHistoryKeepsHistoryAndUnlinksCandidate() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.update(
        id: id, expectedVersion: 1, value: value(200), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      let candidate = try DuplicateReview.Candidate(id: id, version: 2, value: value(200))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: nil, interpretation: value(100))
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: [candidate])
      try store.delete(id: id, expectedVersion: 2, removeHistory: false)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.history(id: id).count, 1)
      XCTAssertEqual(try reopened.citationStatus(id: id, version: 1), .deletedRetained)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [])
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.interpretation, value(100))
    }

    func testPendingCandidateVersionRemainsObservableWhenRecordChanges() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let other = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      let candidate = try DuplicateReview.Candidate(id: id, version: 1, value: value(100))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: nil, interpretation: value(100))
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: [candidate])
      try other.update(
        id: id, expectedVersion: 1, value: value(200), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertEqual(try store.syntheticReview(id: reviewID)?.candidates.first?.version, 1)
      XCTAssertEqual(try store.current(id: id)?.version, 2)
      let staleID = UUID()
      XCTAssertThrowsError(
        try store.stageSyntheticReview(id: staleID, event: event, candidates: [candidate]))
      XCTAssertNil(try store.syntheticReview(id: staleID))
    }

    func testV1MigrationPreservesCurrentRevisionAndDeletedCitation() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let active = UUID()
      let deleted = UUID()
      let old = try hex(value(100))
      let new = try hex(value(200))
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      let sql = """
        CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT
          NULL);
        CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB NOT
          NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0), time REAL
          NOT NULL, PRIMARY KEY(id, version));
        CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL);
        INSERT INTO records VALUES ('\(active.uuidString)', 2, X'\(new)');
        INSERT INTO revisions VALUES ('\(active.uuidString)', 2, X'\(old)', X'\(new)', 'manual', 1);
        INSERT INTO tombstones VALUES ('\(deleted.uuidString)');
        INSERT INTO revisions VALUES ('\(deleted.uuidString)', 2, X'\(old)', X'\(new)', 'manual',
          1);
        PRAGMA user_version = 1;
        """
      XCTAssertEqual(sqlite3_exec(connection, sql, nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      let store = try LedgerRepository(url: url)
      XCTAssertEqual(try store.current(id: active)?.value, value(200))
      XCTAssertEqual(try store.history(id: active).first?.before, value(100))
      XCTAssertEqual(try store.citationStatus(id: deleted, version: 1), .deletedRetained)
      XCTAssertEqual(try store.totals(), ["VND": 200])
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: active)?.version, 2)
      connection = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(connection, "PRAGMA user_version", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(sqlite3_column_int(statement, 0), 4)
      sqlite3_finalize(statement)
      sqlite3_close(connection)
    }

    func testUnexpectedV1SchemaIsRejectedWithoutMigration() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection,
          "CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, "
            + "value BLOB NOT NULL); INSERT INTO records VALUES ('synthetic', 1, X'01'); PRAGMA "
            + "user_version = 1",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      connection = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(
          connection, "SELECT version FROM records WHERE id = 'synthetic'", -1, &statement, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(sqlite3_column_int(statement, 0), 1)
      sqlite3_finalize(statement)
      sqlite3_close(connection)
    }

    func testUnexpectedV2TableIsRejectedWithoutDeletingIt() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      _ = try LedgerRepository(url: url)
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection,
          "CREATE TABLE synthetic_extra (value TEXT); INSERT INTO synthetic_extra VALUES "
            + "('synthetic')",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      connection = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(connection, "SELECT value FROM synthetic_extra", -1, &statement, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(String(cString: try XCTUnwrap(sqlite3_column_text(statement, 0))), "synthetic")
      sqlite3_finalize(statement)
      sqlite3_close(connection)
    }

    func testUnexpectedV2TriggerIsRejectedWithoutDeletingData() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: value(100))
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection,
          "CREATE TRIGGER synthetic_unexpected AFTER INSERT ON records BEGIN SELECT 1; END",
          nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      XCTAssertEqual(
        sqlite3_exec(connection, "DROP TRIGGER synthetic_unexpected", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      XCTAssertEqual(try LedgerRepository(url: url).current(id: id)?.value, value(100))
    }
  }
#endif
