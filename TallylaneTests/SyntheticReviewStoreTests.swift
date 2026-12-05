#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticReviewStoreTests: XCTestCase {
    func testAutomaticAmbiguityPersistsWithoutCreatingSpending() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      try store.create(id: id, value: value(100))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: nil, interpretation: value(100))
      let candidate = try DuplicateReview.Candidate(id: id, version: 1, value: value(100))
      let reviewID = UUID()
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: [candidate])
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [id])
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.interpretation, value(100))
      XCTAssertEqual(try reopened.totals(), ["VND": 100])
    }

    func testDistinctUnverifiedInputsAreNotSuppressedAndSourceIsPreserved() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let record = UUID()
      try store.create(id: record, value: value(100))
      let identity = try DuplicateReview.Identity(
        namespace: .init("synthetic-namespace"), eventID: .init("synthetic-event"))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: .supplied(identity), interpretation: value(100))
      let candidate = try DuplicateReview.Candidate(id: record, version: 1, value: value(100))
      let first = UUID()
      let second = UUID()
      try store.stageSyntheticReview(id: first, event: event, candidates: [candidate])
      XCTAssertThrowsError(
        try store.stageSyntheticReview(id: first, event: event, candidates: [candidate])
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .storageFailure)
      }
      try store.stageSyntheticReview(id: second, event: event, candidates: [candidate])
      let reopened = try LedgerRepository(url: url)
      let review = try XCTUnwrap(reopened.syntheticReview(id: first))
      XCTAssertEqual(review.origin, .automatic)
      XCTAssertEqual(review.namespace, Array("synthetic-namespace".utf8))
      XCTAssertEqual(review.eventID, Array("synthetic-event".utf8))
      XCTAssertEqual(review.candidates.first?.version, 1)
      XCTAssertNotNil(try reopened.syntheticReview(id: second))
      XCTAssertEqual(try reopened.totals(), ["VND": 100])
    }

    func testStaleCandidateRollsBackWholeStagingAcrossWriters() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let first = try LedgerRepository(url: url)
      let other = try LedgerRepository(url: url)
      let a = UUID()
      let b = UUID()
      let reviewID = UUID()
      try first.create(id: a, value: value(100))
      try first.create(id: b, value: value(100))
      let candidates = [
        try DuplicateReview.Candidate(id: a, version: 1, value: value(100)),
        try DuplicateReview.Candidate(id: b, version: 1, value: value(100)),
      ]
      try other.update(
        id: b, expectedVersion: 1, value: value(200), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: nil, interpretation: value(100))
      XCTAssertThrowsError(
        try first.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertNil(try reopened.syntheticReview(id: reviewID))
      XCTAssertEqual(try reopened.totals(), ["VND": 300])
    }

    func testInjectedLinkFailureRollsBackReviewAndFirstLink() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let a = UUID()
      let b = UUID()
      let reviewID = UUID()
      try store.create(id: a, value: value(100))
      try store.create(id: b, value: value(100))
      let candidates = [
        try DuplicateReview.Candidate(id: a, version: 1, value: value(100)),
        try DuplicateReview.Candidate(id: b, version: 1, value: value(100)),
      ]
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      let trigger =
        "CREATE TRIGGER synthetic_abort BEFORE INSERT ON pending_candidates WHEN (SELECT COUNT(*) FROM pending_candidates WHERE review_id = NEW.review_id) = 1 BEGIN SELECT RAISE(ABORT, 'synthetic'); END"
      XCTAssertEqual(sqlite3_exec(db, trigger, nil, nil, nil), SQLITE_OK)
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: nil, interpretation: value(100))
      XCTAssertThrowsError(
        try store.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .storageFailure)
      }
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM pending_candidates", -1, &statement, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(sqlite3_column_int(statement, 0), 0)
      sqlite3_finalize(statement)
      XCTAssertEqual(sqlite3_exec(db, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertNil(try LedgerRepository(url: url).syntheticReview(id: reviewID))
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      XCTAssertEqual(try store.syntheticReview(id: reviewID)?.candidateIDs.count, 2)
    }

    func testDeletingCandidatesKeepsIndependentInputAndRemainingLinks() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let a = UUID()
      let b = UUID()
      let reviewID = UUID()
      try store.create(id: a, value: value(100))
      try store.create(id: b, value: value(100))
      let candidates = [
        try DuplicateReview.Candidate(id: a, version: 1, value: value(100)),
        try DuplicateReview.Candidate(id: b, version: 1, value: value(100)),
      ]
      let identity = try DuplicateReview.Identity(
        namespace: .init("synthetic-independent"), eventID: .init("synthetic-event"))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: .supplied(identity), interpretation: value(200))
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      try store.delete(id: a, expectedVersion: 1, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [b])
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.interpretation, value(200))
      try reopened.delete(id: b, expectedVersion: 1, removeHistory: true)
      let empty = try XCTUnwrap(LedgerRepository(url: url).syntheticReview(id: reviewID))
      XCTAssertTrue(empty.candidateIDs.isEmpty)
      XCTAssertEqual(empty.interpretation, value(200))
      XCTAssertEqual(empty.namespace, Array("synthetic-independent".utf8))
      XCTAssertEqual(empty.eventID, Array("synthetic-event".utf8))
      XCTAssertEqual(try reopened.totals(), [:])
      try reopened.discardSyntheticReview(id: reviewID)
      XCTAssertNil(try reopened.syntheticReview(id: reviewID))
    }

    func testDeleteFailureRollsBackCandidateUnlinkAndTombstone() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      let candidate = try DuplicateReview.Candidate(id: id, version: 1, value: value(100))
      try store.stageSyntheticReview(
        id: reviewID, event: .init(origin: .automatic, evidence: nil, interpretation: value(100)),
        candidates: [candidate])
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          db,
          "CREATE TRIGGER synthetic_abort BEFORE DELETE ON records BEGIN SELECT RAISE(ABORT, 'synthetic'); END",
          nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(try store.delete(id: id, expectedVersion: 1, removeHistory: true))
      XCTAssertEqual(sqlite3_exec(db, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [id])
      XCTAssertEqual(try reopened.current(id: id)?.value, value(100))
      try reopened.delete(id: id, expectedVersion: 1, removeHistory: true)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [])
    }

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
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      let sql = """
        CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT NULL);
        CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB NOT NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0), time REAL NOT NULL, PRIMARY KEY(id, version));
        CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL);
        INSERT INTO records VALUES ('\(active.uuidString)', 2, X'\(new)');
        INSERT INTO revisions VALUES ('\(active.uuidString)', 2, X'\(old)', X'\(new)', 'manual', 1);
        INSERT INTO tombstones VALUES ('\(deleted.uuidString)');
        INSERT INTO revisions VALUES ('\(deleted.uuidString)', 2, X'\(old)', X'\(new)', 'manual', 1);
        PRAGMA user_version = 1;
        """
      XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      let store = try LedgerRepository(url: url)
      XCTAssertEqual(try store.current(id: active)?.value, value(200))
      XCTAssertEqual(try store.history(id: active).first?.before, value(100))
      XCTAssertEqual(try store.citationStatus(id: deleted, version: 1), .deletedRetained)
      XCTAssertEqual(try store.totals(), ["VND": 200])
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: active)?.version, 2)
      db = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(sqlite3_column_int(statement, 0), 3)
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }

    func testUnexpectedV1SchemaIsRejectedWithoutMigration() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          db,
          "CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT NULL); INSERT INTO records VALUES ('synthetic', 1, X'01'); PRAGMA user_version = 1",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      db = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(
          db, "SELECT version FROM records WHERE id = 'synthetic'", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(sqlite3_column_int(statement, 0), 1)
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }

    func testUnexpectedV2TableIsRejectedWithoutDeletingIt() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      _ = try LedgerRepository(url: url)
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          db,
          "CREATE TABLE synthetic_extra (value TEXT); INSERT INTO synthetic_extra VALUES ('synthetic')",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      db = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(db, "SELECT value FROM synthetic_extra", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(String(cString: try XCTUnwrap(sqlite3_column_text(statement, 0))), "synthetic")
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }

    func testUnexpectedV2TriggerIsRejectedWithoutDeletingData() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: value(100))
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          db, "CREATE TRIGGER synthetic_unexpected AFTER INSERT ON records BEGIN SELECT 1; END",
          nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      XCTAssertEqual(
        sqlite3_exec(db, "DROP TRIGGER synthetic_unexpected", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertEqual(try LedgerRepository(url: url).current(id: id)?.value, value(100))
    }

    private func hex(_ value: LedgerValue) throws -> String {
      try JSONEncoder().encode(value).map { String(format: "%02x", $0) }.joined()
    }

    private func value(_ units: Int64) -> LedgerValue {
      LedgerValue(
        minorUnits: units, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "synthetic-account", accountConfirmed: true, sourceID: nil,
        sourceConfirmed: false, occurredAt: Date(timeIntervalSince1970: 0))
    }

    private func temporaryStore() throws -> (URL, URL) {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      return (directory.appendingPathComponent("ledger.sqlite"), directory)
    }
  }
#endif
