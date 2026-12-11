// Minimal reproduction of the frozen v0002 `V2Scoring.differingIDs` hazards. Compile with the
// UNCHANGED frozen files Tools/TallylaneAFMEvaluation/ClassificationV2/V2Cases.swift and
// V2Scoring.swift (see ../test-repetition-comparison.sh). No model, no network.
//
// Mode argument:
//   order   different order hides a real disagreement; prints the result and exits 0
//   longer  a longer later repetition has its extra case ignored; prints the result and exits 0
//   shorter a shorter later repetition: expected to trap with "Index out of range" (non-zero exit)

let cases = V2Fixture.cases
let a = cases[0]
let b = cases[1]
let c = cases[2]

func run(_ item: V2Case, _ label: V2Label) -> V2Run {
  V2Run(item: item, outcome: .prediction(label: label, ambiguity: nil), seconds: 0.1)
}

let mode = CommandLine.arguments.count == 2 ? CommandLine.arguments[1] : ""
switch mode {
case "order":
  // a: expense then income, b: income then expense. Both disagree, yet positions match.
  let rep1 = [run(a, .expense), run(b, .income)]
  let rep2 = [run(b, .expense), run(a, .income)]
  print("order:", V2Scoring.differingIDs([rep1, rep2]))  // expected: []
case "longer":
  let rep1 = [run(a, .expense), run(b, .income)]
  let rep2 = [run(a, .expense), run(b, .income), run(c, .refund)]
  print("longer:", V2Scoring.differingIDs([rep1, rep2]))  // expected: [] (c ignored)
case "shorter":
  let rep1 = [run(a, .expense), run(b, .income), run(c, .refund)]
  let rep2 = [run(a, .expense), run(b, .income)]
  print("shorter: calling differingIDs; a trap is expected next")
  print(V2Scoring.differingIDs([rep1, rep2]))  // expected: Fatal error: Index out of range
  print("shorter: UNEXPECTED, no trap")
default:
  print("usage: repro order|longer|shorter")
}
