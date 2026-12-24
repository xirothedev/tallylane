// Fail-closed comparison of repeated evaluation outcomes. Pure Swift, no model framework.
//
// Successor to the frozen `V2Scoring.differingIDs` (v0002 ClassificationV2), which is kept
// unchanged as evidence. That function indexes every repetition by the first repetition's
// positions: a shorter later repetition traps (index out of range), a longer one has its extra
// cases ignored, and a different order compares different cases. This type never does any of
// these. It returns a comparison only when every repetition has the same unique case ids in the
// same order; otherwise it returns the reasons, and no agreement or disagreement is reported.

/// One recorded outcome for one case in one repetition.
struct RepetitionOutcome: Equatable, Sendable {
  let caseID: String
  let token: String
}

enum RepetitionMismatch: Equatable, Sendable {
  case noRepetitions
  case singleRepetition
  case emptyRepetition(repetition: Int)
  case duplicateCaseID(repetition: Int, caseID: String)
  case lengthDiffers(repetition: Int, expected: Int, actual: Int)
  case missingCaseIDs(repetition: Int, caseIDs: [String])
  case unexpectedCaseIDs(repetition: Int, caseIDs: [String])
  case orderDiffers(repetition: Int, position: Int, expected: String, actual: String)
}

enum RepetitionComparison: Equatable, Sendable {
  /// All repetitions are aligned.
  ///
  /// `differingCaseIDs` lists, in the first repetition's order, the cases whose tokens are not
  /// identical across repetitions.
  case aligned(caseCount: Int, repetitionCount: Int, differingCaseIDs: [String])
  /// The repetitions cannot be compared.
  ///
  /// No case is reported as agreeing or differing.
  case notComparable([RepetitionMismatch])

  /// Repetitions are numbered from 1 in mismatch reports.
  static func compare(_ repetitions: [[RepetitionOutcome]]) -> RepetitionComparison {
    guard let first = repetitions.first else { return .notComparable([.noRepetitions]) }
    guard repetitions.count > 1 else { return .notComparable([.singleRepetition]) }
    let shapeProblems = Self.shapeProblems(in: repetitions)
    if !shapeProblems.isEmpty { return .notComparable(shapeProblems) }

    let alignmentProblems = Self.alignmentProblems(repetitions, expectedIDs: first.map(\.caseID))
    if !alignmentProblems.isEmpty { return .notComparable(alignmentProblems) }

    let differing = first.indices.filter { position in
      Set(repetitions.map { $0[position].token }).count > 1
    }
    return .aligned(
      caseCount: first.count, repetitionCount: repetitions.count,
      differingCaseIDs: differing.map { first[$0].caseID })
  }

  private static func shapeProblems(in repetitions: [[RepetitionOutcome]]) -> [RepetitionMismatch] {
    var problems: [RepetitionMismatch] = []
    for (offset, repetition) in repetitions.enumerated() {
      let number = offset + 1
      if repetition.isEmpty { problems.append(.emptyRepetition(repetition: number)) }
      var seen = Set<String>()
      for outcome in repetition where !seen.insert(outcome.caseID).inserted {
        problems.append(.duplicateCaseID(repetition: number, caseID: outcome.caseID))
      }
    }
    return problems
  }

  private static func alignmentProblems(
    _ repetitions: [[RepetitionOutcome]], expectedIDs: [String]
  ) -> [RepetitionMismatch] {
    var problems: [RepetitionMismatch] = []
    let expectedSet = Set(expectedIDs)
    for (offset, repetition) in repetitions.enumerated().dropFirst() {
      problems.append(
        contentsOf: alignmentProblems(
          repetition, number: offset + 1, expectedIDs: expectedIDs, expectedSet: expectedSet))
    }
    return problems
  }

  private static func alignmentProblems(
    _ repetition: [RepetitionOutcome], number: Int, expectedIDs: [String], expectedSet: Set<String>
  ) -> [RepetitionMismatch] {
    var problems: [RepetitionMismatch] = []
    let ids = repetition.map(\.caseID)
    let idSet = Set(ids)
    let missing = expectedIDs.filter { !idSet.contains($0) }
    let unexpected = ids.filter { !expectedSet.contains($0) }
    if ids.count != expectedIDs.count {
      problems.append(
        .lengthDiffers(repetition: number, expected: expectedIDs.count, actual: ids.count))
    }
    if !missing.isEmpty { problems.append(.missingCaseIDs(repetition: number, caseIDs: missing)) }
    if !unexpected.isEmpty {
      problems.append(.unexpectedCaseIDs(repetition: number, caseIDs: unexpected))
    }
    if missing.isEmpty, unexpected.isEmpty, ids.count == expectedIDs.count,
      let position = expectedIDs.indices.first(where: { expectedIDs[$0] != ids[$0] })
    {
      problems.append(
        .orderDiffers(
          repetition: number, position: position, expected: expectedIDs[position],
          actual: ids[position]))
    }
    return problems
  }
}
