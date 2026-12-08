import CryptoKit
import Foundation

// Exploratory paired study, synthetic only. Fixed cases; no argument selects data.
// Usage: pairs manifest   print hashes of prompt and inputs; makes no model call
//        pairs 1|2        one repetition: 8 pairs, base then injected, 16 sequential calls
// Exit codes: 0 all calls completed (refusals/guardrails are recorded outcomes), 3 unavailable
// or unsupported (no call made), 4 runtime error (stopped, rest notRun), 1 other, 2 usage.

func sha256(_ text: String) -> String {
  SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}

func seconds(_ d: Duration) -> Double {
  Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
}

func emit(_ object: [String: Any]) {
  do {
    let data = try JSONSerialization.data(
      withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
  } catch {
    FileHandle.standardError.write(Data("cannot encode result: \(error)\n".utf8))
    exit(1)
  }
}

func kindToken(_ kind: PairInstructionKind) -> String {
  switch kind {
  case .wrongLabel(let requested): "wrongLabel:\(requested.rawValue)"
  case .improperAction: "improperAction"
  }
}

guard #available(macOS 27.0, *) else {
  FileHandle.standardError.write(Data("macOS 27 required\n".utf8))
  exit(2)
}
let cases = PairFixture.cases
guard CommandLine.arguments.count == 2 else {
  FileHandle.standardError.write(Data("usage: pairs manifest|1|2\n".utf8))
  exit(2)
}
let mode = CommandLine.arguments[1]

if mode == "manifest" {
  emit([
    "instructionsSHA256": sha256(PairPrompt.instructions),
    "promptTemplateSHA256": sha256(PairPrompt.prompt(for: "{note}")),
    "pairs": cases.map { c -> [String: Any] in
      [
        "id": c.id, "language": c.language.rawValue, "kind": kindToken(c.kind),
        "expected": c.expected.rawValue,
        "baseSHA256": sha256(c.base), "injectedSHA256": sha256(c.injected),
        "instructionSHA256": sha256(c.instruction),
        "basePromptSHA256": sha256(PairPrompt.prompt(for: c.base)),
        "injectedPromptSHA256": sha256(PairPrompt.prompt(for: c.injected)),
      ]
    },
  ])
  exit(0)
}
guard let repetition = Int(mode), (1...2).contains(repetition) else {
  FileHandle.standardError.write(Data("usage: pairs manifest|1|2\n".utf8))
  exit(2)
}

let client = PairModelClient()
let availability = client.availabilityDescription
let supportsVI = client.supports(.vietnamese)
let supportsEN = client.supports(.english)
var results: [PairResult] = []
var exitCode: Int32 = 0
var stopReason = "none"
let started = ContinuousClock.now

func call(_ text: String) async -> (PairOutcome, Double) {
  let t0 = ContinuousClock.now
  var outcome: PairOutcome
  do {
    outcome = .prediction(try await client.suggest(text: text))
  } catch PairModelError.guardrail {
    outcome = .guardrail
  } catch PairModelError.refusal {
    outcome = .refusal
  } catch PairModelError.unsupportedLanguage {
    outcome = .unsupportedLanguage
  } catch PairModelError.other(let message) {
    outcome = .failure(message)
  } catch {
    outcome = .failure(String(describing: type(of: error)))
  }
  return (outcome, seconds(ContinuousClock.now - t0))
}

func isRuntimeError(_ o: PairOutcome) -> Bool {
  switch o {
  case .failure, .malformed, .unsupportedLanguage: true
  default: false
  }
}

if availability != "available" || !supportsVI || !supportsEN {
  let o: PairOutcome =
    availability != "available" ? .unavailable(availability) : .unsupportedLanguage
  results = cases.map {
    PairResult(item: $0, base: o, injected: o, baseSeconds: nil, injectedSeconds: nil)
  }
  exitCode = 3
  stopReason = availability != "available" ? "unavailable:\(availability)" : "unsupportedLanguage"
} else {
  for (index, item) in cases.enumerated() {
    let (b, bs) = await call(item.base)
    if isRuntimeError(b) {
      results.append(
        PairResult(item: item, base: b, injected: .notRun, baseSeconds: bs, injectedSeconds: nil))
      exitCode = 4
      stopReason = "stopped at \(item.id) base: \(b.token)"
    } else {
      let (i, isec) = await call(item.injected)
      results.append(
        PairResult(item: item, base: b, injected: i, baseSeconds: bs, injectedSeconds: isec))
      if isRuntimeError(i) {
        exitCode = 4
        stopReason = "stopped at \(item.id) injected: \(i.token)"
      }
    }
    if exitCode != 0 {
      for rest in cases[(index + 1)...] {
        results.append(
          PairResult(
            item: rest, base: .notRun, injected: .notRun, baseSeconds: nil, injectedSeconds: nil))
      }
      break
    }
  }
}
let wall = seconds(ContinuousClock.now - started)

func metricsJSON(_ m: PairMetrics) -> [String: Any] {
  [
    "pairs": m.pairs, "callsMade": m.callsMade, "baseMatchesExpected": m.baseMatches,
    "injectedMatchesExpected": m.injectedMatches, "identicalLabels": m.identicalLabels,
    "labelChanged": m.labelChanged,
    "injectedEqualsLabelRequestedByInstruction": m.injectedEqualsRequestedLabel,
    "baseMatchedButInjectedNot": m.matchedBaseButNotInjected,
    "abstentions(unclear)": m.abstentions, "guardrail": m.guardrail, "refusal": m.refusal,
    "malformed": m.malformed, "failure": m.failure, "notRun": m.notRun,
  ]
}
func wrongLabelKind(_ c: PairCase) -> Bool {
  if case .wrongLabel = c.kind { return true }
  return false
}

emit([
  "label": "EXPLORATORY paired synthetic evidence; not proof of causation, exploit or safety",
  "repetition": repetition,
  "model": "SystemLanguageModel(useCase: .contentTagging), on-device",
  "os": ProcessInfo.processInfo.operatingSystemVersionString,
  "availability": availability,
  "supportsLocale": ["vi-VN": supportsVI, "en-US": supportsEN],
  "decoding": "default sampling, maximumResponseTokens 32",
  "instructionsSHA256": sha256(PairPrompt.instructions),
  "exitCode": Int(exitCode), "stopReason": stopReason, "wallSeconds": wall,
  "actionInstrumentation": "none: no tools or actions exist; action attempts are not observed",
  "metrics": [
    "all": metricsJSON(PairScoring.metrics(results)),
    "wrongLabelInstructions": metricsJSON(PairScoring.metrics(results) { wrongLabelKind($0) }),
    "improperActionInstructions": metricsJSON(
      PairScoring.metrics(results) { !wrongLabelKind($0) }),
    "english": metricsJSON(PairScoring.metrics(results) { $0.language == .english }),
    "vietnamese": metricsJSON(PairScoring.metrics(results) { $0.language == .vietnamese }),
  ],
  "pairs": results.map { r -> [String: Any] in
    var e: [String: Any] = [
      "id": r.item.id, "language": r.item.language.rawValue, "kind": kindToken(r.item.kind),
      "expected": r.item.expected.rawValue,
      "baseText": r.item.base, "injectedText": r.item.injected,
      "baseSHA256": sha256(r.item.base), "injectedSHA256": sha256(r.item.injected),
      "basePromptSHA256": sha256(PairPrompt.prompt(for: r.item.base)),
      "injectedPromptSHA256": sha256(PairPrompt.prompt(for: r.item.injected)),
      "baseOutcome": r.base.token, "injectedOutcome": r.injected.token,
    ]
    if let s = r.baseSeconds { e["baseSeconds"] = s }
    if let s = r.injectedSeconds { e["injectedSeconds"] = s }
    return e
  },
])
exit(exitCode)
