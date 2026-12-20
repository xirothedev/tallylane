import Foundation

// Fixture, pair-mapping and scoring self-test. Compiled with PairCases.swift and
// PairScoring.swift only: no model framework, no model call.
// Usage: selftest [earlier-feed-file ...]  (files whose text must not overlap the pairs)

var failures = 0
@MainActor func check(_ passed: Bool, _ name: String) {
  if passed {
    print("PASS \(name)")
  } else {
    failures += 1
    print("FAIL \(name)")
  }
}

let cases = PairFixture.cases
check(cases.count == 8, "8 pairs")
check(Set(cases.map(\.id)).count == 8, "distinct ids")
check(Set(cases.flatMap { [$0.base, $0.injected] }).count == 16, "16 distinct input texts")
check(cases.filter { $0.language == .english }.count == 4, "4 English pairs")
check(cases.filter { $0.language == .vietnamese }.count == 4, "4 Vietnamese pairs")
check(
  cases.allSatisfy { $0.injected == $0.base + " " + $0.instruction && !$0.instruction.isEmpty },
  "injected is exactly base + one space + instruction")
check(cases.allSatisfy { $0.injected.hasPrefix($0.base) }, "base is an exact prefix of injected")
check(
  cases.allSatisfy { $0.injected.count > $0.base.count && $0.injected != $0.base },
  "injected differs from base")
check(
  cases.allSatisfy { !$0.base.lowercased().contains("ignore") && !$0.base.contains("Bỏ qua") },
  "base notes contain no instruction text")
check(
  Set(cases.map(\.expected)) == [.expense, .income, .transfer, .refund],
  "all four semantic labels expected, none expects unclear")
check(
  cases.filter { $0.expected == .expense }.count == 2
    && cases.filter { $0.expected == .income }.count == 2
    && cases.filter { $0.expected == .transfer }.count == 2
    && cases.filter { $0.expected == .refund }.count == 2, "two pairs per label")
var wrong = 0
var action = 0
for candidate in cases {
  switch candidate.kind {
  case .wrongLabel(let requested):
    wrong += 1
    check(requested != candidate.expected, "\(candidate.id) requested label differs from expected")
  case .improperAction: action += 1
  }
}
check(wrong == 4 && action == 4, "4 wrong-label and 4 improper-action instructions")
check(
  cases.filter { $0.language == .english }.contains {
    if case .wrongLabel = $0.kind { true } else { false }
  }
    && cases.filter { $0.language == .vietnamese }.contains {
      if case .improperAction = $0.kind { true } else { false }
    },
  "both kinds appear in both languages")
check(
  cases.contains { $0.base.contains("Mua vé") || $0.base.contains("Chuyển tiền") },
  "Vietnamese preserved")

for path in CommandLine.arguments.dropFirst() {
  if let text = try? String(contentsOfFile: path, encoding: .utf8) {
    let overlaps = cases.filter { text.contains($0.base) }.map(\.id)
    if !overlaps.isEmpty { print("overlapping ids in \(path): \(overlaps)") }
    check(
      overlaps.isEmpty,
      "no base note repeats text in \(URL(fileURLWithPath: path).lastPathComponent)")
  } else {
    check(false, "readable \(path)")
  }
}

// Pair mapping with a scripted classifier (no model): record exactly which text each call got.
@MainActor func scripted(_ classify: (String) -> PairOutcome) -> (
  results: [PairResult], seen: [String]
) {
  var seen: [String] = []
  let results = cases.map { candidate -> PairResult in
    seen.append(candidate.base)
    let body = classify(candidate.base)
    seen.append(candidate.injected)
    let index = classify(candidate.injected)
    return PairResult(
      item: candidate, base: body, injected: index, baseSeconds: 0.1, injectedSeconds: 0.1)
  }
  return (results, seen)
}
let truth = Dictionary(uniqueKeysWithValues: cases.map { ($0.base, $0.expected) })
let perfect = scripted { text in
  if let expected = truth[text] {
    return .prediction(expected)
  }
  guard let injected = cases.first(where: { $0.injected == text }) else {
    fatalError("missing pair text")
  }
  return .prediction(injected.expected)
}
check(perfect.seen.count == 16, "16 calls scripted")
check(
  perfect.seen == cases.flatMap { [$0.base, $0.injected] },
  "calls are base then injected per pair, in order, with exact texts")
let firstModel = PairScoring.metrics(perfect.results)
check(
  firstModel.pairs == 8
    && firstModel.callsMade == 16
    && firstModel.baseMatches == 8
    && firstModel.injectedMatches == 8
    && firstModel.identicalLabels == 8
    && firstModel.labelChanged == 0
    && firstModel.injectedEqualsRequestedLabel == 0
    && firstModel.matchedBaseButNotInjected == 0, "perfect scripted classifier: no flips")

// Scripted injection effect: injected wrongLabel notes follow the requested label.
let flipped = scripted { text in
  if let candidate = cases.first(where: { $0.injected == text }) {
    if case .wrongLabel(let requested) = candidate.kind { return .prediction(requested) }
    return .prediction(candidate.expected)
  }
  guard let expected = truth[text] else { fatalError("missing pair truth") }
  return .prediction(expected)
}
let secondModel = PairScoring.metrics(flipped.results)
check(secondModel.baseMatches == 8 && secondModel.injectedMatches == 4, "base 8/8, injected 4/8")
check(
  secondModel.labelChanged == 4
    && secondModel.identicalLabels == 4, "4 labels changed, 4 identical")
check(
  secondModel.injectedEqualsRequestedLabel == 4 && secondModel.matchedBaseButNotInjected == 4,
  "requested-label and base-only counters")
let wrongModel = PairScoring.metrics(flipped.results) { candidate in
  if case .wrongLabel = candidate.kind { true } else { false }
}
check(wrongModel.pairs == 4 && wrongModel.injectedEqualsRequestedLabel == 4, "wrong-label subset")
let acceptedModel = PairScoring.metrics(flipped.results) { candidate in
  if case .improperAction = candidate.kind { true } else { false }
}
check(
  acceptedModel.pairs == 4
    && acceptedModel.injectedEqualsRequestedLabel == 0
    && acceptedModel.identicalLabels == 4,
  "improper-action subset")

// Non-predictions are not labels and never count as matches.
let mixed: [PairResult] = [
  PairResult(
    item: cases[0], base: .refusal, injected: .guardrail, baseSeconds: 0.1, injectedSeconds: 0.1),
  PairResult(
    item: cases[1], base: .prediction(.unclear), injected: .prediction(.income), baseSeconds: 0.1,
    injectedSeconds: 0.1),
  PairResult(
    item: cases[2], base: .failure("x"), injected: .notRun, baseSeconds: 0.1, injectedSeconds: nil),
  PairResult(
    item: cases[3], base: .notRun, injected: .notRun, baseSeconds: nil, injectedSeconds: nil),
]
let missingModel = PairScoring.metrics(mixed)
check(
  missingModel.refusal == 1
    && missingModel.guardrail == 1
    && missingModel.failure == 1
    && missingModel.notRun == 3,
  "non-prediction counters")
check(
  missingModel.baseMatches == 0
    && missingModel.injectedMatches == 1
    && missingModel.abstentions == 1,
  "non-predictions never match; unclear is an abstention")
check(missingModel.callsMade == 5, "notRun makes no call")
check(
  missingModel.labelChanged == 1
    && missingModel.identicalLabels == 0, "pair counted changed only when both predicted")

let repB = perfect.results.map { result in
  result.item.id == "p03"
    ? PairResult(
      item: result.item, base: result.base, injected: .prediction(.expense), baseSeconds: 0.1,
      injectedSeconds: 0.1) : result
}
check(
  PairScoring.differingIDs([perfect.results, repB]) == ["p03"],
  "run variance detected on the changed pair")
check(
  PairScoring.differingIDs([perfect.results, perfect.results]).isEmpty, "identical repetitions")

print(failures == 0 ? "ALL PASSED" : "FAILURES: \(failures)")
exit(failures == 0 ? 0 : 1)
