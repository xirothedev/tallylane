#if canImport(Tallylane) && DEBUG
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticDecisionTests {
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
        let connection = try installAbort(url, operation, table)
        XCTAssertThrowsError(
          try store.commitSyntheticOverwrite(
            preview, candidateID: id, origin: "manual", at: Date(timeIntervalSince1970: 1)))
        try removeAbort(connection)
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
        let connection = try installAbort(url, operation, table)
        XCTAssertThrowsError(try store.commitSyntheticSeparate(preview, newID: newID))
        try removeAbort(connection)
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
      let connection = try installAbort(url, "DELETE", "manual_reviews")
      XCTAssertThrowsError(try store.discardSyntheticManualReview(id: reviewID))
      try removeAbort(connection)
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
      let connection = try installAbort(url, "DELETE", "owned_observations")
      XCTAssertThrowsError(try store.delete(id: id, expectedVersion: 2, removeHistory: true))
      try removeAbort(connection)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, value(200))
      XCTAssertEqual(try reopened.history(id: id).count, 1)
      XCTAssertEqual(try reopened.syntheticObservations(owner: id).count, 1)
      try reopened.delete(id: id, expectedVersion: 2, removeHistory: true)
      XCTAssertTrue(try reopened.syntheticObservations(owner: id).isEmpty)
    }

  }
#endif
