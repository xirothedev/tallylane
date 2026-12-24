#if canImport(Tallylane)
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  final class DuplicateReviewTests: XCTestCase {
    func testAmbiguousAutomaticItemRequiresInboxReview() async throws {
      let id = UUID()
      let result = try DuplicateReview.assess(
        event(.automatic), observed: [], candidates: [candidate(id, 1, 100)])
      guard case .review(let review) = result else { return XCTFail("Expected review") }
      XCTAssertEqual(review.destination, .inbox)
      XCTAssertEqual(review.candidateIDs, [id])
      XCTAssertThrowsError(try review.plan(.addSeparately)) {
        XCTAssertEqual($0 as? DuplicateReview.ValidationError, .notManual)
      }
    }

    #if DEBUG
      func testSyntheticReliableReplayAndIdentityConflicts() async throws {
        let identity = try source("synthetic-provider", "event-1")
        let id = UUID()
        let original = event(.automatic, evidence: .syntheticStable(identity))
        let prior = observed(identity, id)
        for _ in 0..<2 {
          let result = try DuplicateReview.assess(original, observed: [prior], candidates: [])
          guard case .syntheticReplay(let existing) = result else {
            return XCTFail("Expected synthetic replay")
          }
          XCTAssertEqual(existing, id)
        }
        let changed = event(.automatic, evidence: .syntheticStable(identity), amount: 101)
        let conflict = try DuplicateReview.assess(changed, observed: [prior], candidates: [])
        guard case .identityReview(let destination, let ids, let concern) = conflict else {
          return XCTFail("Expected identity review")
        }
        XCTAssertEqual(destination, .inbox)
        XCTAssertEqual(ids, [id])
        XCTAssertEqual(concern, .conflictingInterpretation)
        let unverified = event(.manual, evidence: .supplied(identity))
        let ambiguous = try DuplicateReview.assess(unverified, observed: [prior], candidates: [])
        guard case .identityReview(let route, _, let reason) = ambiguous else {
          return XCTFail("Unverified identifier cannot prove replay")
        }
        XCTAssertEqual(route, .manualReview)
        XCTAssertEqual(reason, .unverified)
        let repeated = try DuplicateReview.assess(
          original, observed: [prior, prior], candidates: [])
        guard case .identityReview(_, _, .multipleObservations) = repeated else {
          return XCTFail("Conflicting index must not silently deduplicate")
        }
      }

    #endif

    func testIdenticalDistinctEventsRemainPossibleAndCrossSourceIsAmbiguous() async throws {
      let first = try source("synthetic-provider", "event-1")
      let second = try source("synthetic-provider", "event-2")
      let other = try source("other-provider", "event-1")
      let id = UUID()
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: value(100))
      try store.create(id: UUID(), value: value(100))
      XCTAssertEqual(try store.totals(), ["VND": 200])
      let prior = observed(first, id)
      let distinct = try DuplicateReview.assess(
        event(.automatic, evidence: evidence(second)), observed: [prior], candidates: [])
      guard case .noKnownMatches = distinct else {
        return XCTFail("Distinct IDs must not be treated as replay")
      }
      let crossSource = try DuplicateReview.assess(
        event(.automatic, evidence: .supplied(other)), observed: [prior],
        candidates: [candidate(id, 1, 100)])
      guard case .review(let review) = crossSource else {
        return XCTFail("Cross-source similarity is ambiguous")
      }
      XCTAssertEqual(review.destination, .inbox)
      XCTAssertEqual(review.candidateIDs, [id])
    }

    func testManualPreviewCarriesPriorSourcesAndStaleVersionConflicts() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let other = try LedgerRepository(url: url)
      let id = UUID()
      let before = value(100)
      try store.create(id: id, value: before)
      let identity = try source("synthetic-provider", "event-1")
      let prior = observed(identity, id)
      let incoming = event(.manual, amount: 200)
      let result = try DuplicateReview.assess(
        incoming, observed: [prior], candidates: [candidate(id, 1, 100)])
      guard case .review(let review) = result,
        case .overwrite(let preview) = try review.plan(.overwrite(id))
      else { return XCTFail("Expected overwrite preview") }
      XCTAssertEqual(preview.transactionID, id)
      XCTAssertEqual(preview.expectedVersion, 1)
      XCTAssertEqual(preview.before, before)
      XCTAssertEqual(preview.after, value(200))
      XCTAssertEqual(preview.priorEvents.count, 1)
      XCTAssertEqual(preview.priorEvents.first?.evidence.identity, identity)
      XCTAssertThrowsError(try review.plan(.overwrite(UUID())))
      try other.update(
        id: id, expectedVersion: 1, value: value(150), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertThrowsError(
        try store.update(
          id: preview.transactionID, expectedVersion: preview.expectedVersion, value: preview.after,
          origin: "manual", at: Date(timeIntervalSince1970: 2))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try store.current(id: id)?.value, value(150))
      XCTAssertEqual(try store.history(id: id).count, 1)
    }

    func testManualAddSeparatelyHasWarningAndLinksAndCancelDoesNotWrite() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let id = UUID()
      try store.create(id: id, value: value(100))
      let incoming = event(.manual, amount: 100)
      let result = try DuplicateReview.assess(
        incoming, observed: [], candidates: [candidate(id, 1, 100)])
      guard case .review(let review) = result else { return XCTFail("Expected manual review") }
      guard
        case .addSeparately(let event, let linked, let warning) = try review.plan(.addSeparately)
      else { return XCTFail("Expected separate plan") }
      XCTAssertEqual(event.interpretation, value(100))
      XCTAssertEqual(linked, [id])
      XCTAssertEqual(warning, .possibleDoubleCounting)
      guard case .cancelled = try review.plan(.cancel) else { return XCTFail("Expected cancel") }
      XCTAssertEqual(try store.current(id: id)?.value, value(100))
      XCTAssertEqual(try store.totals(), ["VND": 100])
      XCTAssertTrue(try store.history(id: id).isEmpty)
    }

    func testIdentifiersAreValidatedWithoutNormalizingIdentity() async throws {
      for bad in ["", "  ", "id\n", String(repeating: "a", count: 257)] {
        XCTAssertThrowsError(try DuplicateReview.Namespace(bad))
        XCTAssertThrowsError(try DuplicateReview.EventID(bad))
      }
      XCTAssertNotEqual(try DuplicateReview.EventID("é"), try DuplicateReview.EventID("e\u{301}"))
      XCTAssertNotEqual(try source("one", "id"), try source("two", "id"))
      XCTAssertThrowsError(try DuplicateReview.Candidate(id: UUID(), version: 0, value: value(100)))
      let repeated = try candidate(UUID(), 1, 100)
      XCTAssertThrowsError(
        try DuplicateReview.assess(event(.manual), observed: [], candidates: [repeated, repeated])
      ) {
        XCTAssertEqual($0 as? DuplicateReview.ValidationError, .repeatedCandidate)
      }
    }

    func testDeleteAllRemovesExistingSourceFieldAndAllowsSyntheticReimport() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      let original = value(100, sourceID: "synthetic-source")
      try store.create(id: id, value: original)
      try store.update(
        id: id, expectedVersion: 1, value: value(200, sourceID: "synthetic-source"),
        origin: "manual", at: Date(timeIntervalSince1970: 1))
      try store.delete(id: id, expectedVersion: 2, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertNil(try reopened.current(id: id))
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
      XCTAssertEqual(try reopened.citationStatus(id: id, version: 1), .deletedUnavailable)
      XCTAssertThrowsError(try reopened.create(id: id, value: original))
      let reimportedID = UUID()
      try reopened.create(id: reimportedID, value: original)
      XCTAssertEqual(try reopened.current(id: reimportedID)?.value, original)
      XCTAssertEqual(try reopened.totals(), ["VND": 100])
    }

    func testFailedDeleteRollsBackRecordAndHistoryAndTombstone() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: value(100, sourceID: "synthetic-source"))
      let edited = value(200, sourceID: "synthetic-source")
      try store.update(
        id: id, expectedVersion: 1, value: edited, origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          connection,
          "CREATE TRIGGER synthetic_abort BEFORE DELETE ON revisions BEGIN SELECT RAISE(ABORT, "
            + "'synthetic'); END",
          nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(try store.delete(id: id, expectedVersion: 2, removeHistory: true))
      XCTAssertEqual(
        sqlite3_exec(connection, "DROP TRIGGER synthetic_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, edited)
      XCTAssertEqual(try reopened.history(id: id).count, 1)
      XCTAssertEqual(try reopened.totals(), ["VND": 200])
      // A second delete can insert its tombstone only if the failed transaction rolled it back.
      try reopened.delete(id: id, expectedVersion: 2, removeHistory: true)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
    }

    private func value(_ amount: Int64, sourceID: String? = nil) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "synthetic-account", accountConfirmed: true, sourceID: sourceID,
        sourceConfirmed: sourceID != nil, occurredAt: Date(timeIntervalSince1970: 10))
    }
    private func source(_ namespace: String, _ id: String) throws -> DuplicateReview.Identity {
      DuplicateReview.Identity(namespace: try .init(namespace), eventID: try .init(id))
    }
    private func event(
      _ origin: DuplicateReview.Origin, evidence: DuplicateReview.Evidence? = nil,
      amount: Int64 = 100
    ) -> DuplicateReview.Event {
      DuplicateReview.Event(origin: origin, evidence: evidence, interpretation: value(amount))
    }
    private func observed(_ identity: DuplicateReview.Identity, _ transactionID: UUID)
      -> DuplicateReview.ObservedEvent
    {
      DuplicateReview.ObservedEvent(
        evidence: evidence(identity), interpretation: value(100),
        transactionID: transactionID)
    }
    private func evidence(_ identity: DuplicateReview.Identity) -> DuplicateReview.Evidence {
      #if DEBUG
        .syntheticStable(identity)
      #else
        .supplied(identity)
      #endif
    }
    private func candidate(_ id: UUID, _ version: Int64, _ amount: Int64) throws
      -> DuplicateReview.Candidate
    {
      try DuplicateReview.Candidate(id: id, version: version, value: value(amount))
    }
    private func temporaryStore() throws -> (URL, URL) {
      #if DEBUG
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (directory.appendingPathComponent("ledger.sqlite"), directory)
      #else
        throw XCTSkip("Synthetic URL repository is unavailable in Release")
      #endif
    }
  }
#endif
