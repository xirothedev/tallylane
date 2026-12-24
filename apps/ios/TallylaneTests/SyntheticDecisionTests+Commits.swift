#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticDecisionTests {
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
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection, "UPDATE manual_reviews SET snapshot = X'\(changed)'", nil, nil, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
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

  }
#endif
