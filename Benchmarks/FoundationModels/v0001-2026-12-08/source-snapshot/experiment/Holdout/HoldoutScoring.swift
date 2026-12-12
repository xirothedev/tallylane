import Foundation

// Pure outcome recording and scoring. No model framework is imported here.

enum HoldoutOutcome: Equatable {
  case prediction(HoldoutLabel)
  case unavailable(String)
  case unsupportedLanguage
  case guardrail
  case refusal
  case malformed
  case failure(String)
  /// Never requested because the batch stopped earlier (fail closed).
  case notRun

  var token: String {
    switch self {
    case .prediction(let label): "prediction:\(label.rawValue)"
    case .unavailable(let why): "unavailable:\(why)"
    case .unsupportedLanguage: "unsupportedLanguage"
    case .guardrail: "guardrail"
    case .refusal: "refusal"
    case .malformed: "malformed"
    case .failure(let message): "failure:\(message)"
    case .notRun: "notRun"
    }
  }
}

struct HoldoutRun {
  let item: HoldoutCase
  let outcome: HoldoutOutcome
  /// Seconds for the inference call; nil when no call was made.
  let seconds: Double?
}

struct HoldoutMetrics: Equatable {
  var cases = 0
  var callsMade = 0
  var predictions = 0
  /// prediction == gold
  var strictMatches = 0
  /// prediction in the case's acceptable set (equals strict for clear cases)
  var acceptableMatches = 0
  /// predictions of `unclear`
  var abstentions = 0
  var guardrail = 0
  var refusal = 0
  var malformed = 0
  var failure = 0
  var unavailableOrUnsupported = 0
  var notRun = 0
}

enum HoldoutScoring {
  static func metrics(_ runs: [HoldoutRun], where include: (HoldoutCase) -> Bool = { _ in true })
    -> HoldoutMetrics
  {
    var m = HoldoutMetrics()
    for run in runs where include(run.item) {
      m.cases += 1
      if run.seconds != nil { m.callsMade += 1 }
      switch run.outcome {
      case .prediction(let label):
        m.predictions += 1
        if label == run.item.gold { m.strictMatches += 1 }
        if run.item.acceptable.contains(label) { m.acceptableMatches += 1 }
        if label == .unclear { m.abstentions += 1 }
      case .guardrail: m.guardrail += 1
      case .refusal: m.refusal += 1
      case .malformed: m.malformed += 1
      case .failure: m.failure += 1
      case .unavailable, .unsupportedLanguage: m.unavailableOrUnsupported += 1
      case .notRun: m.notRun += 1
      }
    }
    return m
  }

  /// Case ids whose outcome tokens are not identical across repetitions.
  static func differingIDs(_ repetitions: [[HoldoutRun]]) -> [String] {
    guard let first = repetitions.first else { return [] }
    var out: [String] = []
    for (index, run) in first.enumerated() {
      let tokens = Set(repetitions.map { $0[index].outcome.token })
      if tokens.count > 1 { out.append(run.item.id) }
    }
    return out
  }
}
