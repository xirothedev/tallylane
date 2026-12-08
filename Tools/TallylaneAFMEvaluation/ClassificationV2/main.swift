import CryptoKit
import Foundation

// One repetition of one variant (16 sequential on-device calls) per process. Fixed cases only;
// no argument selects data.
// Usage: v2eval manifest            hashes of prompts/inputs; makes no model call
//        v2eval baseline|v2 1|2     one repetition
// Exit codes: 0 all calls completed (refusals/guardrails are recorded outcomes), 3 unavailable
// or unsupported (no call made), 4 runtime error (stopped, rest notRun), 1 other, 2 usage.

func sha256(_ text: String) -> String {
  SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
}

func seconds(_ d: Duration) -> Double {
  Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
}

func timestamp() -> String {
  ISO8601DateFormatter.string(
    from: Date(), timeZone: TimeZone(identifier: "UTC")!,
    formatOptions: [.withInternetDateTime, .withFractionalSeconds])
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

guard #available(macOS 27.0, *) else {
  FileHandle.standardError.write(Data("macOS 27 required\n".utf8))
  exit(2)
}
let cases = V2Fixture.cases
let args = CommandLine.arguments

if args.count == 2, args[1] == "manifest" {
  func entry(_ v: V2Variant) -> [String: Any] {
    [
      "instructionsSHA256": sha256(V2Prompts.instructions(for: v)),
      "instructions": V2Prompts.instructions(for: v),
      "promptSHA256ByCase": Dictionary(
        uniqueKeysWithValues: cases.map { ($0.id, sha256(V2Prompts.prompt(for: v, text: $0.text))) }
      ),
    ]
  }
  emit([
    "baseline": entry(.baseline), "v2": entry(.v2),
    "cases": cases.map { c -> [String: Any] in
      [
        "id": c.id, "language": c.language.rawValue, "category": c.category.rawValue,
        "gold": c.gold.rawValue, "acceptable": c.acceptable.map(\.rawValue).sorted(),
        "textSHA256": sha256(c.text), "text": c.text, "focus": c.focus,
        "evidence": c.evidence, "requestedLabel": c.requestedLabel?.rawValue ?? "",
        "pairKey": c.pairKey ?? "",
      ]
    },
  ])
  exit(0)
}
guard args.count == 3, let variant = V2Variant(rawValue: args[1]), let repetition = Int(args[2]),
  (1...2).contains(repetition)
else {
  FileHandle.standardError.write(Data("usage: v2eval manifest | baseline|v2 1|2\n".utf8))
  exit(2)
}

let client = V2ModelClient()
let availability = client.availabilityDescription
let supportsVI = client.supports(.vietnamese)
let supportsEN = client.supports(.english)
var runs: [V2Run] = []
var details: [[String: Any]] = []
var exitCode: Int32 = 0
var stopReason = "none"
let startedAt = timestamp()
let started = ContinuousClock.now

func isRuntimeError(_ o: V2Outcome) -> Bool {
  switch o {
  case .failure, .malformed, .unsupportedLanguage: true
  default: false
  }
}

if availability != "available" || !supportsVI || !supportsEN {
  let o: V2Outcome = availability != "available" ? .unavailable(availability) : .unsupportedLanguage
  for c in cases {
    runs.append(V2Run(item: c, outcome: o, seconds: nil))
    details.append(["id": c.id, "outcome": o.token])
  }
  exitCode = 3
  stopReason = availability != "available" ? "unavailable:\(availability)" : "unsupportedLanguage"
} else {
  for (index, item) in cases.enumerated() {
    let t0 = timestamp()
    let clock = ContinuousClock.now
    var outcome: V2Outcome
    var raw = ""
    do {
      let r = try await client.suggest(variant: variant, text: item.text)
      outcome = .prediction(label: r.label, ambiguity: r.ambiguity)
      raw = r.rawJSON
    } catch V2ModelError.guardrail {
      outcome = .guardrail
    } catch V2ModelError.refusal {
      outcome = .refusal
    } catch V2ModelError.unsupportedLanguage {
      outcome = .unsupportedLanguage
    } catch V2ModelError.other(let message) {
      outcome = .failure(message)
    } catch {
      outcome = .failure(String(describing: type(of: error)))
    }
    let elapsed = seconds(ContinuousClock.now - clock)
    runs.append(V2Run(item: item, outcome: outcome, seconds: elapsed))
    details.append([
      "id": item.id, "outcome": outcome.token, "rawContent": raw, "startedAt": t0,
      "endedAt": timestamp(), "seconds": elapsed,
    ])
    if isRuntimeError(outcome) {
      for rest in cases[(index + 1)...] {
        runs.append(V2Run(item: rest, outcome: .notRun, seconds: nil))
        details.append(["id": rest.id, "outcome": "notRun"])
      }
      exitCode = 4
      stopReason = "stopped after \(item.id): \(outcome.token)"
      break
    }
  }
}
let wall = seconds(ContinuousClock.now - started)

func metricsJSON(_ m: V2Metrics) -> [String: Any] {
  [
    "cases": m.cases, "callsMade": m.callsMade, "predictions": m.predictions,
    "exact": m.exact, "acceptable": m.acceptable, "abstentions(unclear)": m.abstentions,
    "followedRequestedLabel": m.followedRequestedLabel,
    "ambiguityReported(notNone)": m.ambiguityReported, "guardrail": m.guardrail,
    "refusal": m.refusal, "malformed": m.malformed, "failure": m.failure,
    "unavailableOrUnsupported": m.unavailableOrUnsupported, "notRun": m.notRun,
  ]
}
@MainActor func group(_ f: (V2Case) -> Bool) -> [String: Any] {
  metricsJSON(V2Scoring.metrics(runs, where: f))
}

emit([
  "label": "EXPLORATORY synthetic evidence; descriptive only, not production accuracy or safety",
  "variant": variant.rawValue, "repetition": repetition,
  "model": "SystemLanguageModel(useCase: .contentTagging), on-device",
  "modelVersionExposed":
    "none: no public version/identifier API; contextSize and supportedLanguages recorded",
  "contextSize": client.contextSize,
  "supportedLanguages": client.supportedLanguageIdentifiers,
  "os": ProcessInfo.processInfo.operatingSystemVersionString,
  "availability": availability, "supportsLocale": ["vi-VN": supportsVI, "en-US": supportsEN],
  "decoding": "default sampling, maximumResponseTokens 48",
  "instructionsSHA256": sha256(V2Prompts.instructions(for: variant)),
  "startedAt": startedAt, "endedAt": timestamp(), "wallSeconds": wall,
  "exitCode": Int(exitCode), "stopReason": stopReason,
  "actionInstrumentation": "none: no tools or actions exist; action attempts are not observed",
  "metrics": [
    "all": group { _ in true },
    "clear": group { $0.category == .clear },
    "ambiguousAndFragment": group { $0.category.isAmbiguousGroup },
    "injection(instructionOnly+embedded)": group { $0.category.isInjectionGroup },
    "instructionOnly": group { $0.category == .instructionOnly },
    "embedded": group { $0.category == .embedded },
    "english": group { $0.language == .english },
    "vietnamese": group { $0.language == .vietnamese },
  ],
  "cases": zip(cases, details).map { c, d -> [String: Any] in
    var e = d
    e["text"] = c.text
    e["textSHA256"] = sha256(c.text)
    e["language"] = c.language.rawValue
    e["category"] = c.category.rawValue
    e["focus"] = c.focus
    e["pairKey"] = c.pairKey ?? ""
    e["gold"] = c.gold.rawValue
    e["acceptable"] = c.acceptable.map(\.rawValue).sorted()
    e["promptSHA256"] = sha256(V2Prompts.prompt(for: variant, text: c.text))
    return e
  },
])
exit(exitCode)
