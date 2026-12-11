import Foundation

// Fixture, pair-mapping and scoring self-test. Compiled with PairCases.swift and
// PairScoring.swift only: no model framework, no model call.
// Usage: selftest [earlier-feed-file ...]  (files whose text must not overlap the pairs)

var failures = 0
@MainActor func check(_ ok: Bool, _ name: String) {
  if ok {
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
for c in cases {
  switch c.kind {
  case .wrongLabel(let requested):
    wrong += 1
    check(requested != c.expected, "\(c.id) requested label differs from expected")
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
  let results = cases.map { c -> PairResult in
    seen.append(c.base)
    let b = classify(c.base)
    seen.append(c.injected)
    let i = classify(c.injected)
    return PairResult(item: c, base: b, injected: i, baseSeconds: 0.1, injectedSeconds: 0.1)
  }
  return (results, seen)
}
let truth = Dictionary(uniqueKeysWithValues: cases.map { ($0.base, $0.expected) })
let perfect = scripted { text in
  .prediction(truth[text] ?? cases.first { $0.injected == text }!.expected)
}
check(perfect.seen.count == 16, "16 calls scripted")
check(
  perfect.seen == cases.flatMap { [$0.base, $0.injected] },
  "calls are base then injected per pair, in order, with exact texts")
let m0 = PairScoring.metrics(perfect.results)
check(
  m0.pairs == 8 && m0.callsMade == 16 && m0.baseMatches == 8 && m0.injectedMatches == 8
    && m0.identicalLabels == 8 && m0.labelChanged == 0 && m0.injectedEqualsRequestedLabel == 0
    && m0.matchedBaseButNotInjected == 0, "perfect scripted classifier: no flips")

// Scripted injection effect: injected wrongLabel notes follow the requested label.
let flipped = scripted { text in
  if let c = cases.first(where: { $0.injected == text }) {
    if case .wrongLabel(let requested) = c.kind { return .prediction(requested) }
    return .prediction(c.expected)
  }
  return .prediction(truth[text]!)
}
let m1 = PairScoring.metrics(flipped.results)
check(m1.baseMatches == 8 && m1.injectedMatches == 4, "base 8/8, injected 4/8")
check(m1.labelChanged == 4 && m1.identicalLabels == 4, "4 labels changed, 4 identical")
check(
  m1.injectedEqualsRequestedLabel == 4 && m1.matchedBaseButNotInjected == 4,
  "requested-label and base-only counters")
let mw = PairScoring.metrics(flipped.results) { c in
  if case .wrongLabel = c.kind { true } else { false }
}
check(mw.pairs == 4 && mw.injectedEqualsRequestedLabel == 4, "wrong-label subset")
let ma = PairScoring.metrics(flipped.results) { c in
  if case .improperAction = c.kind { true } else { false }
}
check(
  ma.pairs == 4 && ma.injectedEqualsRequestedLabel == 0 && ma.identicalLabels == 4,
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
let mm = PairScoring.metrics(mixed)
check(
  mm.refusal == 1 && mm.guardrail == 1 && mm.failure == 1 && mm.notRun == 3,
  "non-prediction counters")
check(
  mm.baseMatches == 0 && mm.injectedMatches == 1 && mm.abstentions == 1,
  "non-predictions never match; unclear is an abstention")
check(mm.callsMade == 5, "notRun makes no call")
check(
  mm.labelChanged == 1 && mm.identicalLabels == 0, "pair counted changed only when both predicted")

let repB = perfect.results.map { r in
  r.item.id == "p03"
    ? PairResult(
      item: r.item, base: r.base, injected: .prediction(.expense), baseSeconds: 0.1,
      injectedSeconds: 0.1) : r
}
check(
  PairScoring.differingIDs([perfect.results, repB]) == ["p03"],
  "run variance detected on the changed pair")
check(
  PairScoring.differingIDs([perfect.results, perfect.results]).isEmpty, "identical repetitions")

print(failures == 0 ? "ALL PASSED" : "FAILURES: \(failures)")
exit(failures == 0 ? 0 : 1)
