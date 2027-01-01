#if canImport(Tallylane)
  import Foundation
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

    func testManualAddSeparatelyHasWarningAndLinksAndCancelDoesNotWrite() async throws {
      let id = UUID()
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
  }
#endif
