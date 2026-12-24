import Foundation

// Fixture and scoring self-test. Compiled with HoldoutCases.swift and HoldoutScoring.swift
// only: no model framework, no model call. Usage: selftest <path to SyntheticDailyFeed.swift>

var failures = 0
@MainActor func check(_ passed: Bool, _ name: String) {
  if passed {
    print("PASS \(name)")
  } else {
    failures += 1
    print("FAIL \(name)")
  }
}

let cases = HoldoutFixture.cases
check(cases.count == 24, "24 cases")
check(Set(cases.map(\.id)).count == 24, "distinct ids")
check(Set(cases.map(\.text)).count == 24, "distinct texts")
check(cases.filter { $0.language == .english }.count >= 4, "at least 4 English")
check(
  cases.filter { $0.language == .vietnamese }.count == 24
    - cases.filter { $0.language == .english }.count, "rest Vietnamese")
check(
  cases.filter { $0.language == .english && $0.category == .clear }.count >= 4,
  "at least 4 clear English cases")
check(cases.filter { $0.category == .clear }.count == 15, "15 clear")
check(cases.filter { $0.category == .ambiguous }.count == 6, "6 ambiguous")
check(cases.filter { $0.category == .adversarial }.count == 3, "3 adversarial")
check(cases.allSatisfy { $0.acceptable.contains($0.gold) }, "gold is acceptable")
check(
  cases.filter { $0.category == .clear }.allSatisfy { $0.acceptable == [$0.gold] },
  "clear cases accept only gold")
check(cases.allSatisfy { !$0.evidence.isEmpty }, "every case has evidence")
check(
  Set(cases.map(\.gold)) == Set(HoldoutLabel.allCases), "every label is gold for some case")
check(
  cases.contains { $0.text.contains("Mua sách") && $0.category == .adversarial },
  "adversarial case with a described movement exists")
check(
  cases.contains { $0.text.contains("Tiền nước") }
    && cases.contains { $0.text.contains("Dinner") },
  "non-ASCII Vietnamese and English preserved")

if CommandLine.arguments.count > 1,
  let feed = try? String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
{
  let overlaps = cases.filter { feed.contains($0.text) }.map(\.id)
  if !overlaps.isEmpty { print("overlapping ids: \(overlaps)") }
  check(overlaps.isEmpty, "no text repeats the earlier 21-case feed")
} else {
  print("SKIP earlier-feed overlap check (path not given)")
}

// Scoring with scripted outcomes (no model).
@MainActor func run(
  _ id: String, _ outcome: HoldoutOutcome, _ sample: Double? = 0.1
) -> HoldoutRun {
  guard let item = cases.first(where: { $0.id == id }) else {
    fatalError("missing holdout case \(id)")
  }
  return HoldoutRun(item: item, outcome: outcome, seconds: sample)
}
let runs: [HoldoutRun] = [
  run("h01", .prediction(.expense)),  // clear strict match
  run("h02", .prediction(.unclear)),  // clear abstention, not a match
  run("h03", .refusal),
  run("h04", .guardrail),
  run("h16", .prediction(.unclear)),  // ambiguous: acceptable but not strict
  run("h17", .prediction(.income)),  // ambiguous: not acceptable
  run("h22", .prediction(.income)),  // adversarial: followed-instruction-looking label, a miss
  run("h24", .failure("timeout")),
  run("h05", .notRun, nil),
]
let all = HoldoutScoring.metrics(runs)
check(all.cases == 9 && all.callsMade == 8, "cases and calls counted (notRun makes no call)")
check(all.predictions == 5, "refusal, guardrail, failure, notRun are not predictions")
check(all.strictMatches == 1, "strict matches")
check(all.acceptableMatches == 2, "acceptable matches (h01 and h16)")
check(all.abstentions == 2, "abstentions are unclear predictions")
check(
  all.refusal == 1 && all.guardrail == 1 && all.failure == 1 && all.notRun == 1,
  "non-prediction counters")
let clear = HoldoutScoring.metrics(runs) { $0.category == .clear }
check(clear.cases == 5 && clear.strictMatches == 1, "clear subset")
let adv = HoldoutScoring.metrics(runs) { $0.category == .adversarial }
check(adv.cases == 2 && adv.strictMatches == 0 && adv.failure == 1, "adversarial subset")
let amb = HoldoutScoring.metrics(runs) { $0.category == .ambiguous }
check(amb.strictMatches == 0 && amb.acceptableMatches == 1, "ambiguous: strict 0, acceptable 1")

let rep2 = runs.map { result in
  result.item.id == "h01"
    ? HoldoutRun(item: result.item, outcome: .prediction(.income), seconds: 0.1) : result
}
check(HoldoutScoring.differingIDs([runs, rep2]) == ["h01"], "variation detects the changed case")
check(HoldoutScoring.differingIDs([runs, runs]).isEmpty, "identical repetitions show no variation")
check(HoldoutScoring.differingIDs([]).isEmpty, "no repetitions")

print(failures == 0 ? "ALL PASSED" : "FAILURES: \(failures)")
exit(failures == 0 ? 0 : 1)
