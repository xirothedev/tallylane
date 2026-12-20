#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticReviewStoreTests {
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
      let left = UUID()
      let right = UUID()
      let reviewID = UUID()
      try first.create(id: left, value: value(100))
      try first.create(id: right, value: value(100))
      let candidates = [
        try DuplicateReview.Candidate(id: left, version: 1, value: value(100)),
        try DuplicateReview.Candidate(id: right, version: 1, value: value(100)),
      ]
      try other.update(
        id: right, expectedVersion: 1, value: value(200), origin: "manual",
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
      let left = UUID()
      let right = UUID()
      let reviewID = UUID()
      try store.create(id: left, value: value(100))
      try store.create(id: right, value: value(100))
      let candidates = [
        try DuplicateReview.Candidate(id: left, version: 1, value: value(100)),
        try DuplicateReview.Candidate(id: right, version: 1, value: value(100)),
      ]
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      let trigger =
        "CREATE TRIGGER synthetic_abort BEFORE INSERT ON pending_candidates WHEN (SELECT "
        + "COUNT(*) FROM pending_candidates WHERE review_id = NEW.review_id) = 1 BEGIN SELECT "
        + "RAISE(ABORT, 'synthetic'); END"
      XCTAssertEqual(sqlite3_exec(connection, trigger, nil, nil, nil), SQLITE_OK)
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: nil, interpretation: value(100))
      XCTAssertThrowsError(
        try store.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .storageFailure)
      }
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(
          connection, "SELECT COUNT(*) FROM pending_candidates", -1, &statement, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(sqlite3_column_int(statement, 0), 0)
      sqlite3_finalize(statement)
      XCTAssertEqual(
        sqlite3_exec(connection, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      XCTAssertNil(try LedgerRepository(url: url).syntheticReview(id: reviewID))
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      XCTAssertEqual(try store.syntheticReview(id: reviewID)?.candidateIDs.count, 2)
    }

    func testDeletingCandidatesKeepsIndependentInputAndRemainingLinks() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let left = UUID()
      let right = UUID()
      let reviewID = UUID()
      try store.create(id: left, value: value(100))
      try store.create(id: right, value: value(100))
      let candidates = [
        try DuplicateReview.Candidate(id: left, version: 1, value: value(100)),
        try DuplicateReview.Candidate(id: right, version: 1, value: value(100)),
      ]
      let identity = try DuplicateReview.Identity(
        namespace: .init("synthetic-independent"), eventID: .init("synthetic-event"))
      let event = DuplicateReview.Event(
        origin: .automatic, evidence: .supplied(identity), interpretation: value(200))
      try store.stageSyntheticReview(id: reviewID, event: event, candidates: candidates)
      try store.delete(id: left, expectedVersion: 1, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [right])
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.interpretation, value(200))
      try reopened.delete(id: right, expectedVersion: 1, removeHistory: true)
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
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection,
          "CREATE TRIGGER synthetic_abort BEFORE DELETE ON records BEGIN SELECT RAISE(ABORT, "
            + "'synthetic'); END",
          nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(try store.delete(id: id, expectedVersion: 1, removeHistory: true))
      XCTAssertEqual(
        sqlite3_exec(connection, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [id])
      XCTAssertEqual(try reopened.current(id: id)?.value, value(100))
      try reopened.delete(id: id, expectedVersion: 1, removeHistory: true)
      XCTAssertEqual(try reopened.syntheticReview(id: reviewID)?.candidateIDs, [])
    }

  }
#endif
