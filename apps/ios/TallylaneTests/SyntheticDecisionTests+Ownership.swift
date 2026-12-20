#if canImport(Tallylane) && DEBUG
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticDecisionTests {
    func testHistoryRetainingDeletePreservesOwnedObservationUntilErasure() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let left = UUID()
      let right = UUID()
      let review = UUID()
      try store.create(id: left, value: value(100))
      try store.stageSyntheticManualReview(
        id: review, event: identifiedEvent(100, "synthetic-right"),
        candidates: [candidate(left, 1, 100)])
      try store.commitSyntheticSeparate(
        store.previewSyntheticManualReview(id: review), newID: right)
      try store.delete(id: right, expectedVersion: 1, removeHistory: false)
      XCTAssertEqual(
        try store.syntheticObservations(owner: right).first?.eventID, Array("synthetic-right".utf8))
      XCTAssertEqual(try store.syntheticPossibleMatches(owner: right), [left])
      try store.eraseHistory(id: right, target: .deleted)
      XCTAssertTrue(try store.syntheticObservations(owner: right).isEmpty)
      XCTAssertTrue(try store.syntheticPossibleMatches(owner: right).isEmpty)
      XCTAssertEqual(try store.current(id: left)?.value, value(100))
      let newReview = UUID()
      let reimported = UUID()
      try store.stageSyntheticManualReview(
        id: newReview, event: identifiedEvent(100, "synthetic-right"),
        candidates: [candidate(left, 1, 100)])
      try store.commitSyntheticSeparate(
        store.previewSyntheticManualReview(id: newReview), newID: reimported)
      XCTAssertEqual(
        try store.syntheticObservations(owner: reimported).first?.eventID,
        Array("synthetic-right".utf8)
      )
      XCTAssertEqual(try store.totals(), ["VND": 200])
    }

    func testDeletionRemovesOnlyOwnersEvidenceAndMatchEdges() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store = try LedgerRepository(url: url)
      let left = UUID()
      let right = UUID()
      try store.create(id: left, value: value(100))
      let firstReview = UUID()
      try store.stageSyntheticManualReview(
        id: firstReview, event: identifiedEvent(150, "event-left"),
        candidates: [candidate(left, 1, 100)])
      let first = try store.previewSyntheticManualReview(id: firstReview)
      try store.commitSyntheticOverwrite(
        first, candidateID: left, origin: "manual", at: Date(timeIntervalSince1970: 1))
      let secondReview = UUID()
      try store.stageSyntheticManualReview(
        id: secondReview, event: identifiedEvent(150, "event-right"),
        candidates: [candidate(left, 2, 150)]
      )
      try store.commitSyntheticSeparate(
        store.previewSyntheticManualReview(id: secondReview), newID: right)
      XCTAssertEqual(try store.syntheticObservations(owner: left).count, 1)
      XCTAssertEqual(try store.syntheticObservations(owner: right).count, 1)
      try store.delete(id: left, expectedVersion: 2, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertTrue(try reopened.syntheticObservations(owner: left).isEmpty)
      XCTAssertEqual(try reopened.syntheticObservations(owner: right).count, 1)
      XCTAssertEqual(
        try reopened.syntheticObservations(owner: right).first?.eventID, Array("event-right".utf8))
      XCTAssertTrue(try reopened.syntheticPossibleMatches(owner: right).isEmpty)
      XCTAssertEqual(try reopened.current(id: right)?.value, value(150))
      try reopened.delete(id: right, expectedVersion: 1, removeHistory: false)
      XCTAssertEqual(try reopened.syntheticObservations(owner: right).count, 1)
      try reopened.eraseHistory(id: right, target: .deleted)
      XCTAssertTrue(try reopened.syntheticObservations(owner: right).isEmpty)
    }

  }
#endif
