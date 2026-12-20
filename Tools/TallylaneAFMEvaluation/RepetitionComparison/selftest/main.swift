// Synthetic regression tests for RepetitionComparison. No model, no network, no file access.
// Case ids and tokens are invented for this test and are unrelated to any benchmark corpus.

var failures = 0
var passes = 0

@MainActor func check(_ passed: Bool, _ name: String) {
  if passed {
    passes += 1
    print("PASS \(name)")
  } else {
    failures += 1
    print("FAIL \(name)")
  }
}

func rep(_ pairs: [(String, String)]) -> [RepetitionOutcome] {
  pairs.map { RepetitionOutcome(caseID: $0.0, token: $0.1) }
}

let base = rep([("s1", "A"), ("s2", "B"), ("s3", "C")])

check(
  RepetitionComparison.compare([base, base])
    == .aligned(caseCount: 3, repetitionCount: 2, differingCaseIDs: []),
  "identical repetitions agree")

check(
  RepetitionComparison.compare([base, rep([("s1", "A"), ("s2", "X"), ("s3", "C")])])
    == .aligned(caseCount: 3, repetitionCount: 2, differingCaseIDs: ["s2"]),
  "a changed outcome is reported")

check(
  RepetitionComparison.compare([base, base, rep([("s1", "Z"), ("s2", "B"), ("s3", "C")])])
    == .aligned(caseCount: 3, repetitionCount: 3, differingCaseIDs: ["s1"]),
  "three repetitions")

// The frozen differingIDs traps on this input (index 2 of a two-element array).
check(
  RepetitionComparison.compare([base, rep([("s1", "A"), ("s2", "B")])])
    == .notComparable([
      .lengthDiffers(repetition: 2, expected: 3, actual: 2),
      .missingCaseIDs(repetition: 2, caseIDs: ["s3"]),
    ]),
  "shorter later repetition is not comparable (no trap)")

// The frozen differingIDs ignores s4 here and reports agreement.
check(
  RepetitionComparison.compare([base, rep([("s1", "A"), ("s2", "B"), ("s3", "C"), ("s4", "D")])])
    == .notComparable([
      .lengthDiffers(repetition: 2, expected: 3, actual: 4),
      .unexpectedCaseIDs(repetition: 2, caseIDs: ["s4"]),
    ]),
  "longer later repetition is not comparable (extra case not dropped)")

// The frozen differingIDs compares positions, so this real disagreement is hidden:
// s1 is A then B, s2 is B then A, but position-wise both repetitions read A, B.
let swapped = rep([("s2", "A"), ("s1", "B"), ("s3", "C")])
check(
  RepetitionComparison.compare([base, swapped])
    == .notComparable([.orderDiffers(repetition: 2, position: 0, expected: "s1", actual: "s2")]),
  "different order is not comparable (disagreement not hidden)")

check(
  RepetitionComparison.compare([base, rep([("s1", "A"), ("s2", "B"), ("s9", "C")])])
    == .notComparable([
      .missingCaseIDs(repetition: 2, caseIDs: ["s3"]),
      .unexpectedCaseIDs(repetition: 2, caseIDs: ["s9"]),
    ]),
  "same length, different ids")

check(
  RepetitionComparison.compare([rep([("s1", "A"), ("s1", "A")]), rep([("s1", "A"), ("s1", "A")])])
    == .notComparable([
      .duplicateCaseID(repetition: 1, caseID: "s1"),
      .duplicateCaseID(repetition: 2, caseID: "s1"),
    ]),
  "duplicate ids are not comparable")

check(RepetitionComparison.compare([]) == .notComparable([.noRepetitions]), "no repetitions")
check(
  RepetitionComparison.compare([base]) == .notComparable([.singleRepetition]),
  "one repetition is not evidence of agreement")
check(
  RepetitionComparison.compare([base, []])
    == .notComparable([.emptyRepetition(repetition: 2)]),
  "empty repetition")

print("passed=\(passes) failed=\(failures)")
if failures != 0 { fatalError("RepetitionComparison selftest failed") }
