#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  final class SyntheticDecisionTests: XCTestCase {
    struct V2Fixture {
      var active: UUID
      var deleted: UUID
      var review: UUID
    }

    func createV2Fixture(_ url: URL) throws -> V2Fixture {
      let active = UUID()
      let deleted = UUID()
      let review = UUID()
      let old = try JSONEncoder().encode(value(100)).map { String(format: "%02x", $0) }.joined()
      let new = try JSONEncoder().encode(value(200)).map { String(format: "%02x", $0) }.joined()
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      let sql = """
        CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT
          NULL);
        CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB NOT
          NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0), time REAL
          NOT NULL, PRIMARY KEY(id, version));
        CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL);
        CREATE TABLE pending_reviews (id TEXT PRIMARY KEY NOT NULL, origin TEXT NOT NULL CHECK
          (origin = 'automatic'), snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK
          ((namespace IS NULL AND event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT
          NULL)));
        CREATE TABLE pending_candidates (review_id TEXT NOT NULL, transaction_id TEXT NOT NULL,
          version INTEGER NOT NULL CHECK (version > 0), PRIMARY KEY (review_id, transaction_id));
        INSERT INTO records VALUES ('\(active.uuidString)', 2, X'\(new)');
        INSERT INTO revisions VALUES ('\(active.uuidString)', 2, X'\(old)', X'\(new)', 'manual', 1);
        INSERT INTO tombstones VALUES ('\(deleted.uuidString)');
        INSERT INTO revisions VALUES ('\(deleted.uuidString)', 2, X'\(old)', X'\(new)', 'manual',
          1);
        INSERT INTO pending_reviews VALUES ('\(review.uuidString)', 'automatic', X'\(old)', NULL,
          NULL);
        INSERT INTO pending_candidates VALUES ('\(review.uuidString)', '\(active.uuidString)', 2);
        PRAGMA user_version = 2;
        """
      XCTAssertEqual(sqlite3_exec(connection, sql, nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      return V2Fixture(active: active, deleted: deleted, review: review)
    }

    func schemaVersion(_ url: URL) throws -> Int32 {
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(connection, "PRAGMA user_version", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      let version = sqlite3_column_int(statement, 0)
      sqlite3_finalize(statement)
      sqlite3_close(connection)
      return version
    }

    func installAbort(_ url: URL, _ operation: String, _ table: String) throws
      -> OpaquePointer
    {
      var opened: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &opened), SQLITE_OK)
      let connection = try XCTUnwrap(opened)
      let sql =
        "CREATE TRIGGER synthetic_abort BEFORE \(operation) ON \(table) BEGIN SELECT "
        + "RAISE(ABORT, 'synthetic'); END"
      XCTAssertEqual(sqlite3_exec(connection, sql, nil, nil, nil), SQLITE_OK)
      return connection
    }
    func removeAbort(_ connection: OpaquePointer) throws {
      XCTAssertEqual(
        sqlite3_exec(connection, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
    }

    func value(_ amount: Int64) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "synthetic-account", accountConfirmed: true, sourceID: nil,
        sourceConfirmed: false, occurredAt: Date(timeIntervalSince1970: 1))
    }
    func event(_ amount: Int64) -> DuplicateReview.Event {
      DuplicateReview.Event(origin: .manual, evidence: nil, interpretation: value(amount))
    }
    func identifiedEvent(_ amount: Int64, _ name: String) throws -> DuplicateReview.Event {
      let identity = try DuplicateReview.Identity(
        namespace: .init("synthetic-namespace"), eventID: .init(name))
      return DuplicateReview.Event(
        origin: .manual, evidence: .supplied(identity), interpretation: value(amount))
    }
    func candidate(_ id: UUID, _ version: Int64, _ amount: Int64) throws
      -> DuplicateReview.Candidate
    {
      try DuplicateReview.Candidate(id: id, version: version, value: value(amount))
    }
    func temporaryStore() throws -> (URL, URL) {
      let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      return (root.appendingPathComponent("ledger.sqlite"), root)
    }
  }
#endif
