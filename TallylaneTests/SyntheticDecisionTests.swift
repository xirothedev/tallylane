#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticDecisionTests: XCTestCase {
    func testManualOverwritePersistsRevisionAndOwnedSource() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
      let preview = try store.previewSyntheticManualReview(id: reviewID)
      XCTAssertEqual(preview.candidates.first?.before, value(100))
      XCTAssertEqual(preview.after, value(200))
      try store.commitSyntheticOverwrite(
        preview, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 5))
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, value(200))
      XCTAssertEqual(try reopened.history(id: id).first?.before, value(100))
      XCTAssertEqual(
        try reopened.syntheticObservations(owner: id).first?.interpretation, value(200))
      XCTAssertEqual(try reopened.totals(), ["VND": 200])
      XCTAssertThrowsError(
        try reopened.commitSyntheticOverwrite(
          preview, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 5)))
    }

    func testSeparateDecisionPersistsWarningAndKeepsIdenticalTransactions() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let newID = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(100), candidates: [candidate(id, 1, 100)])
      let preview = try store.previewSyntheticManualReview(id: reviewID)
      try store.commitSyntheticSeparate(preview, newID: newID)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, value(100))
      XCTAssertEqual(try reopened.current(id: newID)?.value, value(100))
      XCTAssertEqual(try reopened.totals(), ["VND": 200])
      XCTAssertEqual(try reopened.syntheticPossibleMatches(owner: newID), [id])
      XCTAssertEqual(try reopened.syntheticObservations(owner: newID).count, 1)
      XCTAssertThrowsError(try reopened.commitSyntheticSeparate(preview, newID: UUID()))
      XCTAssertEqual(try reopened.totals(), ["VND": 200])
    }

    func testStalePreviewAndChangedPendingInputCannotCommit() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let other = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
      let preview = try store.previewSyntheticManualReview(id: reviewID)
      try other.update(
        id: id, expectedVersion: 1, value: value(150), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertThrowsError(
        try store.commitSyntheticOverwrite(
          preview, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 3))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertThrowsError(try store.commitSyntheticSeparate(preview, newID: UUID()))
      XCTAssertEqual(try store.current(id: id)?.value, value(150))
      XCTAssertEqual(try store.history(id: id).count, 1)
      XCTAssertTrue(try store.syntheticObservations(owner: id).isEmpty)
      try store.discardSyntheticManualReview(id: reviewID)
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 2, 150)])
      let later = try store.previewSyntheticManualReview(id: reviewID)
      try store.discardSyntheticManualReview(id: reviewID)
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 2, 150)])
      XCTAssertThrowsError(
        try store.commitSyntheticOverwrite(
          later, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 4))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try store.current(id: id)?.value, value(150))
      let latest = try store.previewSyntheticManualReview(id: reviewID)
      try other.delete(id: id, expectedVersion: 2, removeHistory: true)
      XCTAssertThrowsError(
        try store.commitSyntheticOverwrite(
          latest, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 5)))
      let pending = try XCTUnwrap(store.syntheticManualReview(id: reviewID))
      XCTAssertTrue(pending.candidateIDs.isEmpty)
      XCTAssertEqual(pending.interpretation, value(200))
      XCTAssertEqual(try store.totals(), [:])
    }

    func testCancelAndExplicitDiscardLeaveTransactionsUntouched() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
      _ = try store.previewSyntheticManualReview(id: reviewID)  // Cancellation makes no store call.
      XCTAssertEqual(try store.current(id: id)?.value, value(100))
      XCTAssertTrue(try store.history(id: id).isEmpty)
      try store.discardSyntheticManualReview(id: reviewID)
      XCTAssertThrowsError(try store.previewSyntheticManualReview(id: reviewID))
      XCTAssertEqual(try store.totals(), ["VND": 100])
      XCTAssertTrue(try store.syntheticObservations(owner: id).isEmpty)
    }

    func testChangedPendingSnapshotRejectsPreview() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
      let preview = try store.previewSyntheticManualReview(id: reviewID)
      let changed = try JSONEncoder().encode(value(300)).map { String(format: "%02x", $0) }.joined()
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(db, "UPDATE manual_reviews SET snapshot = X'\(changed)'", nil, nil, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(
        try store.commitSyntheticOverwrite(
          preview, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 2))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try store.current(id: id)?.value, value(100))
      XCTAssertTrue(try store.history(id: id).isEmpty)
      XCTAssertTrue(try store.syntheticObservations(owner: id).isEmpty)
      XCTAssertEqual(try store.syntheticManualReview(id: reviewID)?.interpretation, value(300))
    }

    func testHistoryRetainingDeletePreservesOwnedObservationUntilErasure() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let a = UUID()
      let b = UUID()
      let review = UUID()
      try store.create(id: a, value: value(100))
      try store.stageSyntheticManualReview(
        id: review, event: identifiedEvent(100, "synthetic-b"), candidates: [candidate(a, 1, 100)])
      try store.commitSyntheticSeparate(store.previewSyntheticManualReview(id: review), newID: b)
      try store.delete(id: b, expectedVersion: 1, removeHistory: false)
      XCTAssertEqual(
        try store.syntheticObservations(owner: b).first?.eventID, Array("synthetic-b".utf8))
      XCTAssertEqual(try store.syntheticPossibleMatches(owner: b), [a])
      try store.eraseHistory(id: b, target: .deleted)
      XCTAssertTrue(try store.syntheticObservations(owner: b).isEmpty)
      XCTAssertTrue(try store.syntheticPossibleMatches(owner: b).isEmpty)
      XCTAssertEqual(try store.current(id: a)?.value, value(100))
      let newReview = UUID()
      let reimported = UUID()
      try store.stageSyntheticManualReview(
        id: newReview, event: identifiedEvent(100, "synthetic-b"),
        candidates: [candidate(a, 1, 100)])
      try store.commitSyntheticSeparate(
        store.previewSyntheticManualReview(id: newReview), newID: reimported)
      XCTAssertEqual(
        try store.syntheticObservations(owner: reimported).first?.eventID, Array("synthetic-b".utf8)
      )
      XCTAssertEqual(try store.totals(), ["VND": 200])
    }

    func testDeletionRemovesOnlyOwnersEvidenceAndMatchEdges() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let a = UUID()
      let b = UUID()
      try store.create(id: a, value: value(100))
      let firstReview = UUID()
      try store.stageSyntheticManualReview(
        id: firstReview, event: identifiedEvent(150, "event-a"), candidates: [candidate(a, 1, 100)])
      let first = try store.previewSyntheticManualReview(id: firstReview)
      try store.commitSyntheticOverwrite(
        first, candidateID: a, origin: "manual", at: Date(timeIntervalSince1970: 1))
      let secondReview = UUID()
      try store.stageSyntheticManualReview(
        id: secondReview, event: identifiedEvent(150, "event-b"), candidates: [candidate(a, 2, 150)]
      )
      try store.commitSyntheticSeparate(
        store.previewSyntheticManualReview(id: secondReview), newID: b)
      XCTAssertEqual(try store.syntheticObservations(owner: a).count, 1)
      XCTAssertEqual(try store.syntheticObservations(owner: b).count, 1)
      try store.delete(id: a, expectedVersion: 2, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertTrue(try reopened.syntheticObservations(owner: a).isEmpty)
      XCTAssertEqual(try reopened.syntheticObservations(owner: b).count, 1)
      XCTAssertEqual(
        try reopened.syntheticObservations(owner: b).first?.eventID, Array("event-b".utf8))
      XCTAssertTrue(try reopened.syntheticPossibleMatches(owner: b).isEmpty)
      XCTAssertEqual(try reopened.current(id: b)?.value, value(150))
      try reopened.delete(id: b, expectedVersion: 1, removeHistory: false)
      XCTAssertEqual(try reopened.syntheticObservations(owner: b).count, 1)
      try reopened.eraseHistory(id: b, target: .deleted)
      XCTAssertTrue(try reopened.syntheticObservations(owner: b).isEmpty)
    }

    func testOverwriteRollsBackAtEachWrite() async throws {
      for (operation, table) in [
        ("UPDATE", "records"), ("INSERT", "revisions"),
        ("INSERT", "owned_observations"), ("DELETE", "pending_candidates"),
        ("DELETE", "manual_reviews"),
      ] {
        let (url, root) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LedgerRepository(url: url)
        let id = UUID()
        let reviewID = UUID()
        try store.create(id: id, value: value(100))
        try store.stageSyntheticManualReview(
          id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
        let preview = try store.previewSyntheticManualReview(id: reviewID)
        let db = try installAbort(url, operation, table)
        XCTAssertThrowsError(
          try store.commitSyntheticOverwrite(
            preview, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 1)))
        try removeAbort(db)
        let reopened = try LedgerRepository(url: url)
        XCTAssertEqual(try reopened.current(id: id)?.value, value(100))
        XCTAssertTrue(try reopened.history(id: id).isEmpty)
        XCTAssertTrue(try reopened.syntheticObservations(owner: id).isEmpty)
        XCTAssertEqual(try reopened.previewSyntheticManualReview(id: reviewID).after, value(200))
      }
    }

    func testSeparateDecisionRollsBackAtEachWrite() async throws {
      for (operation, table) in [
        ("INSERT", "records"), ("INSERT", "owned_observations"),
        ("INSERT", "match_links"), ("DELETE", "pending_candidates"),
        ("DELETE", "manual_reviews"),
      ] {
        let (url, root) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LedgerRepository(url: url)
        let id = UUID()
        let newID = UUID()
        let reviewID = UUID()
        try store.create(id: id, value: value(100))
        try store.stageSyntheticManualReview(
          id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
        let preview = try store.previewSyntheticManualReview(id: reviewID)
        let db = try installAbort(url, operation, table)
        XCTAssertThrowsError(try store.commitSyntheticSeparate(preview, newID: newID))
        try removeAbort(db)
        let reopened = try LedgerRepository(url: url)
        XCTAssertNil(try reopened.current(id: newID))
        XCTAssertTrue(try reopened.syntheticObservations(owner: newID).isEmpty)
        XCTAssertTrue(try reopened.syntheticPossibleMatches(owner: newID).isEmpty)
        XCTAssertEqual(try reopened.totals(), ["VND": 100])
        XCTAssertEqual(try reopened.previewSyntheticManualReview(id: reviewID).after, value(200))
      }
    }

    func testDiscardRollbackKeepsPendingInputAndLinks() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let reviewID = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: reviewID, event: event(200), candidates: [candidate(id, 1, 100)])
      let db = try installAbort(url, "DELETE", "manual_reviews")
      XCTAssertThrowsError(try store.discardSyntheticManualReview(id: reviewID))
      try removeAbort(db)
      let preview = try LedgerRepository(url: url).previewSyntheticManualReview(id: reviewID)
      XCTAssertEqual(preview.candidates.map(\.id), [id])
      XCTAssertEqual(preview.after, value(200))
    }

    func testDeleteAllFailureRollsBackOwnedEvidenceAndRecord() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      let review = UUID()
      try store.create(id: id, value: value(100))
      try store.stageSyntheticManualReview(
        id: review, event: identifiedEvent(200, "synthetic-event"),
        candidates: [candidate(id, 1, 100)])
      try store.commitSyntheticOverwrite(
        store.previewSyntheticManualReview(id: review), candidateID: id, origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      let db = try installAbort(url, "DELETE", "owned_observations")
      XCTAssertThrowsError(try store.delete(id: id, expectedVersion: 2, removeHistory: true))
      try removeAbort(db)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, value(200))
      XCTAssertEqual(try reopened.history(id: id).count, 1)
      XCTAssertEqual(try reopened.syntheticObservations(owner: id).count, 1)
      try reopened.delete(id: id, expectedVersion: 2, removeHistory: true)
      XCTAssertTrue(try reopened.syntheticObservations(owner: id).isEmpty)
    }

    func testV2UpgradePreservesPendingRecordsHistoryAndCitation() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let (active, deleted, review) = try createV2Fixture(url)
      let store = try LedgerRepository(url: url)
      XCTAssertEqual(try store.current(id: active)?.value, value(200))
      XCTAssertEqual(try store.history(id: active).first?.before, value(100))
      XCTAssertEqual(try store.citationStatus(id: deleted, version: 1), .deletedRetained)
      XCTAssertEqual(try store.syntheticReview(id: review)?.candidateIDs, [active])
      XCTAssertEqual(try store.syntheticReview(id: review)?.interpretation, value(100))
      XCTAssertEqual(try LedgerRepository(url: url).current(id: active)?.version, 2)
      XCTAssertEqual(try schemaVersion(url), 3)
    }

    func testInjectedV3MigrationFailureLeavesV2Unchanged() async throws {
      for step in 1...4 {
        let (url, root) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let (active, _, review) = try createV2Fixture(url)
        XCTAssertThrowsError(try LedgerRepository(syntheticMigrationFailureURL: url, atStep: step))
        XCTAssertEqual(try schemaVersion(url), 2)
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        var statement: OpaquePointer?
        XCTAssertEqual(
          sqlite3_prepare_v2(
            db,
            "SELECT COUNT(*) FROM sqlite_master WHERE name IN ('manual_reviews', 'owned_observations', 'match_links')",
            -1, &statement, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
        XCTAssertEqual(sqlite3_column_int(statement, 0), 0)
        sqlite3_finalize(statement)
        sqlite3_close(db)
        let reopened = try LedgerRepository(url: url)
        XCTAssertEqual(try reopened.syntheticReview(id: review)?.candidateIDs, [active])
        XCTAssertEqual(try reopened.current(id: active)?.value, value(200))
      }
    }

    private func createV2Fixture(_ url: URL) throws -> (UUID, UUID, UUID) {
      let active = UUID()
      let deleted = UUID()
      let review = UUID()
      let old = try JSONEncoder().encode(value(100)).map { String(format: "%02x", $0) }.joined()
      let new = try JSONEncoder().encode(value(200)).map { String(format: "%02x", $0) }.joined()
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      let sql = """
        CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT NULL);
        CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB NOT NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0), time REAL NOT NULL, PRIMARY KEY(id, version));
        CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL);
        CREATE TABLE pending_reviews (id TEXT PRIMARY KEY NOT NULL, origin TEXT NOT NULL CHECK (origin = 'automatic'), snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK ((namespace IS NULL AND event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT NULL)));
        CREATE TABLE pending_candidates (review_id TEXT NOT NULL, transaction_id TEXT NOT NULL, version INTEGER NOT NULL CHECK (version > 0), PRIMARY KEY (review_id, transaction_id));
        INSERT INTO records VALUES ('\(active.uuidString)', 2, X'\(new)');
        INSERT INTO revisions VALUES ('\(active.uuidString)', 2, X'\(old)', X'\(new)', 'manual', 1);
        INSERT INTO tombstones VALUES ('\(deleted.uuidString)');
        INSERT INTO revisions VALUES ('\(deleted.uuidString)', 2, X'\(old)', X'\(new)', 'manual', 1);
        INSERT INTO pending_reviews VALUES ('\(review.uuidString)', 'automatic', X'\(old)', NULL, NULL);
        INSERT INTO pending_candidates VALUES ('\(review.uuidString)', '\(active.uuidString)', 2);
        PRAGMA user_version = 2;
        """
      XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      return (active, deleted, review)
    }

    private func schemaVersion(_ url: URL) throws -> Int32 {
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      let version = sqlite3_column_int(statement, 0)
      sqlite3_finalize(statement)
      sqlite3_close(db)
      return version
    }

    private func installAbort(_ url: URL, _ operation: String, _ table: String) throws
      -> OpaquePointer
    {
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      let connection = try XCTUnwrap(db)
      let sql =
        "CREATE TRIGGER synthetic_abort BEFORE \(operation) ON \(table) BEGIN SELECT RAISE(ABORT, 'synthetic'); END"
      XCTAssertEqual(sqlite3_exec(connection, sql, nil, nil, nil), SQLITE_OK)
      return connection
    }
    private func removeAbort(_ db: OpaquePointer) throws {
      XCTAssertEqual(sqlite3_exec(db, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
    }

    private func value(_ amount: Int64) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "synthetic-account", accountConfirmed: true, sourceID: nil,
        sourceConfirmed: false, occurredAt: Date(timeIntervalSince1970: 1))
    }
    private func event(_ amount: Int64) -> DuplicateReview.Event {
      DuplicateReview.Event(origin: .manual, evidence: nil, interpretation: value(amount))
    }
    private func identifiedEvent(_ amount: Int64, _ name: String) throws -> DuplicateReview.Event {
      let identity = try DuplicateReview.Identity(
        namespace: .init("synthetic-namespace"), eventID: .init(name))
      return DuplicateReview.Event(
        origin: .manual, evidence: .supplied(identity), interpretation: value(amount))
    }
    private func candidate(_ id: UUID, _ version: Int64, _ amount: Int64) throws
      -> DuplicateReview.Candidate
    {
      try DuplicateReview.Candidate(id: id, version: version, value: value(amount))
    }
    private func temporaryStore() throws -> (URL, URL) {
      let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      return (root.appendingPathComponent("ledger.sqlite"), root)
    }
  }
#endif
