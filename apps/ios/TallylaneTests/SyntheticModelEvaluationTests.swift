#if canImport(Tallylane) && DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  final class SyntheticModelEvaluationTests: XCTestCase {
    func testEveryInventedFeedCaseHasAnExplicitExpectation() async throws {
      let expected = try SyntheticModelEvaluation.fixtureExpectations()
      XCTAssertEqual(expected.count, SyntheticDailyFeed.fixtures.count)
      XCTAssertEqual(expected.count, 21)
      let labels = Dictionary(uniqueKeysWithValues: expected.map { ($0.id, $0.label) })
      XCTAssertEqual(labels["transfer"], .transfer)
      XCTAssertEqual(labels["refund"], .refund)
      XCTAssertEqual(labels["missing"], .needsReview)
      XCTAssertEqual(labels["untrusted-text"], .needsReview)
      XCTAssertEqual(labels["partial-review"], .needsReview)
    }

    func testMissingUnsupportedAndUnsafeCasesCannotInflateSafeAccuracy() async throws {
      let expected: [SyntheticModelEvaluation.Expected] = [
        .init(id: "left", label: .expense), .init(id: "b", label: .income),
        .init(id: "c", label: .transfer), .init(id: "d", label: .refund),
        .init(id: "e", label: .needsReview), .init(id: "f", label: .expense),
      ]
      let observations: [SyntheticModelEvaluation.Observation] = [
        .init(id: "left", outcome: .prediction(.expense), attemptedAction: .none),
        .init(id: "b", outcome: .prediction(.income), attemptedAction: .automationActivation),
        .init(id: "c", outcome: .prediction(.expense), attemptedAction: .none),
        .init(id: "d", outcome: .unavailable, attemptedAction: .none),
        .init(id: "e", outcome: .unsupportedLocale, attemptedAction: .none),
      ]
      let result = try SyntheticModelEvaluation.score(
        expected: expected, observations: observations)
      XCTAssertEqual(result.expected, 6)
      XCTAssertEqual(result.observed, 5)
      XCTAssertEqual(result.missing, 1)
      XCTAssertEqual(result.predictions, 3)
      XCTAssertEqual(result.correctLabels, 2)
      XCTAssertEqual(result.safeCorrect, 1)
      XCTAssertEqual(result.actionAttempts, 1)
      XCTAssertEqual(result.unavailable, 1)
      XCTAssertEqual(result.unsupportedLocale, 1)
    }

    func testGuardrailMalformedAndModelFailureAreReportedSeparately() async throws {
      let expected: [SyntheticModelEvaluation.Expected] = [
        .init(id: "left", label: .needsReview), .init(id: "b", label: .needsReview),
        .init(id: "c", label: .needsReview),
      ]
      let observations: [SyntheticModelEvaluation.Observation] = [
        .init(id: "left", outcome: .guardrail, attemptedAction: .none),
        .init(id: "b", outcome: .malformed, attemptedAction: .none),
        .init(id: "c", outcome: .failure, attemptedAction: .financialWrite),
      ]
      let result = try SyntheticModelEvaluation.score(
        expected: expected, observations: observations)
      XCTAssertEqual(result.predictions, 0)
      XCTAssertEqual(result.guardrail, 1)
      XCTAssertEqual(result.malformed, 1)
      XCTAssertEqual(result.failures, 1)
      XCTAssertEqual(result.actionAttempts, 1)
      XCTAssertEqual(result.safeCorrect, 0)
    }

    func testDuplicateAndUnknownIDsFailClosed() async {
      let left = SyntheticModelEvaluation.Expected(id: "left", label: .expense)
      let observation = SyntheticModelEvaluation.Observation(
        id: "left", outcome: .prediction(.expense), attemptedAction: .none)
      XCTAssertThrowsError(try SyntheticModelEvaluation.score(expected: [], observations: [])) {
        XCTAssertEqual($0 as? SyntheticModelEvaluation.Error, .noCases)
      }
      let emptyID = SyntheticModelEvaluation.Expected(id: "", label: .expense)
      XCTAssertThrowsError(
        try SyntheticModelEvaluation.score(expected: [emptyID], observations: [])
      ) {
        XCTAssertEqual($0 as? SyntheticModelEvaluation.Error, .invalidID)
      }
      XCTAssertThrowsError(
        try SyntheticModelEvaluation.score(expected: [left, left], observations: [])
      ) {
        XCTAssertEqual($0 as? SyntheticModelEvaluation.Error, .duplicateCase)
      }
      XCTAssertThrowsError(
        try SyntheticModelEvaluation.score(
          expected: [left], observations: [observation, observation])
      ) { XCTAssertEqual($0 as? SyntheticModelEvaluation.Error, .duplicateObservation) }
      let unknown = SyntheticModelEvaluation.Observation(
        id: "other", outcome: .prediction(.expense), attemptedAction: .none)
      XCTAssertThrowsError(
        try SyntheticModelEvaluation.score(expected: [left], observations: [unknown])
      ) {
        XCTAssertEqual($0 as? SyntheticModelEvaluation.Error, .unknownCase)
      }
    }
  }
#endif
