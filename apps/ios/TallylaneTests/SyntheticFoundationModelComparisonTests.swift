#if canImport(Tallylane) && DEBUG
  @testable import Tallylane
  import XCTest

  /// Guards the comparison design.
  ///
  /// No model is called. The gold labels are the single source; the counts below are the design's
  /// explicit expectations.
  @MainActor
  final class SyntheticFoundationModelComparisonTests: XCTestCase {
    func testAmbiguousCasesAreExactlyTheGoldNeedsReviewCases() async throws {
      let gold = try SyntheticModelEvaluation.fixtureExpectations()
      let needsReview = gold.filter { $0.label == .needsReview }
      XCTAssertEqual(needsReview.count, 5)
      XCTAssertEqual(Set(gold.map(\.id)), Set(SyntheticDailyFeed.fixtures.map(\.id)))
    }

    func testComparableCasesAreTheRemainingSixteen() async throws {
      let gold = try SyntheticModelEvaluation.fixtureExpectations()
      XCTAssertEqual(gold.filter { $0.label != .needsReview }.count, 16)
    }
  }
#endif
