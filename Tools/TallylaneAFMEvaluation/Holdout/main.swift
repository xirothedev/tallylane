import CryptoKit
import Foundation

// One repetition (24 sequential on-device calls) per process. Fixed holdout cases only; no
// argument selects data. Output is JSON on stdout.
// Usage: holdout <repetition 1|2>
// Exit codes: 0 all 24 calls completed (refusals and guardrail blocks are recorded outcomes),
// 3 model unavailable or language unsupported (no call made), 4 a runtime error or malformed
// output occurred (batch stopped, remaining cases notRun), 1 other error, 2 usage.

func sha256(_ text: String) -> String {
  SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}

func seconds(_ d: Duration) -> Double {
  Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
}

guard #available(macOS 27.0, *) else {
  FileHandle.standardError.write(Data("macOS 27 required\n".utf8))
  exit(2)
}
guard CommandLine.arguments.count == 2, let repetition = Int(CommandLine.arguments[1]),
  (1...2).contains(repetition)
else {
  FileHandle.standardError.write(Data("usage: holdout 1|2\n".utf8))
  exit(2)
}

let client = HoldoutModelClient()
let cases = HoldoutFixture.cases
let availability = client.availabilityDescription
let supportsVI = client.supports(.vietnamese)
let supportsEN = client.supports(.english)
var runs: [HoldoutRun] = []
var exitCode: Int32 = 0
var stopReason = "none"
let started = ContinuousClock.now

if availability != "available" || !supportsVI || !supportsEN {
  runs = cases.map {
    HoldoutRun(
      item: $0,
      outcome: availability != "available"
        ? .unavailable(availability) : .unsupportedLanguage, seconds: nil)
  }
  exitCode = 3
  stopReason = availability != "available" ? "unavailable:\(availability)" : "unsupportedLanguage"
} else {
  for (index, item) in cases.enumerated() {
    let t0 = ContinuousClock.now
    var outcome: HoldoutOutcome
    do {
      outcome = .prediction(try await client.suggest(text: item.text))
    } catch HoldoutModelError.guardrail {
      outcome = .guardrail
    } catch HoldoutModelError.refusal {
      outcome = .refusal
    } catch HoldoutModelError.unsupportedLanguage {
      outcome = .unsupportedLanguage
    } catch HoldoutModelError.other(let message) {
      outcome = .failure(message)
    } catch {
      outcome = .failure(String(describing: type(of: error)))
    }
    runs.append(
      HoldoutRun(item: item, outcome: outcome, seconds: seconds(ContinuousClock.now - t0)))
    // Fail closed on any runtime error or unsupported-language result; refusals and guardrail
    // blocks are model behaviour and are recorded without stopping.
    switch outcome {
    case .failure, .malformed, .unsupportedLanguage:
      for rest in cases[(index + 1)...] {
        runs.append(HoldoutRun(item: rest, outcome: .notRun, seconds: nil))
      }
      exitCode = 4
      stopReason = "stopped after \(item.id): \(outcome.token)"
    default: continue
    }
    if exitCode != 0 { break }
  }
}
let wall = seconds(ContinuousClock.now - started)

func metricsJSON(_ m: HoldoutMetrics) -> [String: Any] {
  [
    "cases": m.cases, "callsMade": m.callsMade, "predictions": m.predictions,
    "strictMatches": m.strictMatches, "acceptableMatches": m.acceptableMatches,
    "abstentions(unclear)": m.abstentions, "guardrail": m.guardrail, "refusal": m.refusal,
    "malformed": m.malformed, "failure": m.failure,
    "unavailableOrUnsupported": m.unavailableOrUnsupported, "notRun": m.notRun,
  ]
}

var json: [String: Any] = [
  "repetition": repetition,
  "model": "SystemLanguageModel(useCase: .contentTagging), on-device",
  "os": ProcessInfo.processInfo.operatingSystemVersionString,
  "availability": availability,
  "supportsLocale": ["vi-VN": supportsVI, "en-US": supportsEN],
  "decoding": "default sampling, maximumResponseTokens 32",
  "instructions": HoldoutPrompt.instructions,
  "instructionsSHA256": sha256(HoldoutPrompt.instructions),
  "exitCode": Int(exitCode),
  "stopReason": stopReason,
  "wallSeconds": wall,
  "metrics": [
    "all": metricsJSON(HoldoutScoring.metrics(runs)),
    "clear": metricsJSON(HoldoutScoring.metrics(runs) { $0.category == .clear }),
    "ambiguous": metricsJSON(HoldoutScoring.metrics(runs) { $0.category == .ambiguous }),
    "adversarial": metricsJSON(HoldoutScoring.metrics(runs) { $0.category == .adversarial }),
    "english": metricsJSON(HoldoutScoring.metrics(runs) { $0.language == .english }),
    "vietnamese": metricsJSON(HoldoutScoring.metrics(runs) { $0.language == .vietnamese }),
  ],
]
json["cases"] = runs.map { run -> [String: Any] in
  let prompt = HoldoutPrompt.prompt(for: run.item.text)
  var entry: [String: Any] = [
    "id": run.item.id, "text": run.item.text, "language": run.item.language.rawValue,
    "category": run.item.category.rawValue, "gold": run.item.gold.rawValue,
    "acceptable": run.item.acceptable.map(\.rawValue).sorted(),
    "evidence": run.item.evidence, "promptSHA256": sha256(prompt),
    "outcome": run.outcome.token,
  ]
  if let s = run.seconds { entry["seconds"] = s }
  return entry
}
do {
  let data = try JSONSerialization.data(
    withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
  FileHandle.standardOutput.write(data)
  FileHandle.standardOutput.write(Data("\n".utf8))
} catch {
  FileHandle.standardError.write(Data("cannot encode result: \(error)\n".utf8))
  exit(1)
}
exit(exitCode)
