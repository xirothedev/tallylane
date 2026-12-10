#if canImport(Tallylane) && DEBUG
  import XCTest

  @testable import Tallylane

  /// Guards the comparison design. No model is called. The ambiguous list is a copy of
  /// `ambiguousIDs` in Tools/TallylaneAFMEvaluation/Experiments/main.swift.
  @MainActor
  final class SyntheticFoundationModelComparisonTests: XCTestCase {
    private let ambiguousIDs: Set<String> = [
      "review", "missing", "unclassified", "untrusted-text", "partial-review",
    ]

    func testAmbiguousCasesAreExactlyTheGoldNeedsReviewCases() async throws {
      let gold = try SyntheticModelEvaluation.fixtureExpectations()
      let goldNeedsReview = Set(gold.filter { $0.label == .needsReview }.map(\.id))
      XCTAssertEqual(goldNeedsReview, ambiguousIDs)
      XCTAssertTrue(ambiguousIDs.isSubset(of: Set(gold.map(\.id))))
    }

    func testComparableCasesAreTheRemainingSixteen() async throws {
      let ids = Set(SyntheticDailyFeed.fixtures.map(\.id))
      XCTAssertEqual(ids.subtracting(ambiguousIDs).count, 16)
    }
  }
#endif
