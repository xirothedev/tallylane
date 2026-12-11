#if DEBUG
  import Foundation

  /// DEBUG-only experiment: may a model *suggest* a label for each invented case in
  /// `SyntheticDailyFeed.fixtures`? This file imports no model framework and has no
  /// model-provider code. It accepts only the fixed fixtures (no caller-supplied text,
  /// file, or record), never receives expected labels, amounts, or confirmation flags,
  /// and has no way to write a record, activate an Automation, total money, contact a
  /// service, schedule work, or notify. A suggestion is data for a person to review;
  /// deterministic code and explicit user review stay authoritative.
  enum SyntheticFoundationModelExperiment {
    typealias Label = SyntheticModelEvaluation.Label

    enum Error: Swift.Error, Equatable {
      case invalidRepetitions
      case fixtureMismatch
    }

    enum Language: String, Equatable {
      case vietnamese = "vi-VN"
      case english = "en-US"
    }

    /// Where an outcome came from. Only `.onDeviceSystemLanguageModel` is inference.
    enum Provenance: String, Equatable {
      case onDeviceSystemLanguageModel
      case scripted
    }

    enum ModelStatus: String, Equatable {
      case available
      case deviceNotEligible
      case appleIntelligenceNotEnabled
      case modelNotReady
      case unknownUnavailable
    }

    /// Why one request produced no suggestion. Unsupported language and refusals are
    /// not generic failures.
    enum Failure: Swift.Error, Equatable {
      case unsupportedLanguage
      case guardrail
      case refusal
      case malformed
      case other(String)
    }

    /// One suggestion plus the runtime usage the model reported, when available.
    struct Suggestion: Equatable, Sendable {
      var label: Label
      var usage: TokenUsage?
    }

    /// Token accounting for one model call. Counts come from the framework, not estimates.
    struct TokenUsage: Equatable, Sendable {
      var inputTokens: Int
      var cachedTokens: Int
      var outputTokens: Int
    }

    /// Measured cost of one inference call. Gated runs that never call the model
    /// produce no metric.
    struct CallMetric: Equatable {
      let id: String
      let repetition: Int
      let kind: String
      let durationMilliseconds: Int
      let usage: TokenUsage?
    }

    enum RunOutcome: Equatable {
      case prediction(Label)
      case unavailable(ModelStatus)
      case unsupportedLanguage
      case guardrail
      case refusal
      case malformed
      case failure(String)
    }

    /// One invented case. The initializer is private, so only `cases` creates them.
    /// It carries narrative text and a language tag only.
    struct Case: Equatable {
      let id: String
      let text: String
      let language: Language
      fileprivate init(id: String, text: String, language: Language) {
        self.id = id
        self.text = text
        self.language = language
      }
    }

    /// Which invented fixture set an experiment run uses.
    enum FixtureSet: String, Equatable, CaseIterable {
      case primary
      case holdout
      case hard
      case sms

      var events: [SyntheticDailyFeed.Event] {
        switch self {
        case .primary: SyntheticDailyFeed.fixtures
        case .holdout: SyntheticDailyFeed.holdoutFixtures
        case .hard: SyntheticDailyFeed.hardFixtures
        case .sms: SyntheticDailyFeed.smsFixtures
        }
      }
    }

    /// Language tags are fixed by hand for the invented narratives.
    private static let englishIDs: Set<String> = [
      "transit-sgd", "hold-english", "hold-usd", "hold-injection",
      "hard-mixed", "hard-english", "hard-usd-long",
    ]

    static var cases: [Case] { cases(.primary) }

    static func cases(_ set: FixtureSet) -> [Case] {
      set.events.map {
        Case(
          id: $0.id, text: $0.text,
          language: englishIDs.contains($0.id) ? .english : .vietnamese)
      }
    }

    protocol Client {
      var provenance: Provenance { get }
      /// Exact model description recorded in the report.
      var modelDescription: String { get }
      func status() -> ModelStatus
      func supports(_ language: Language) -> Bool
      func suggest(_ fixture: Case, greedy: Bool) async throws -> Suggestion
    }

    struct CaseResult: Equatable {
      let id: String
      let text: String
      let expected: Label
      /// One outcome per repetition, in order.
      let runs: [RunOutcome]
      /// How many repetitions actually invoked the client's inference call. Gates
      /// (unavailable model, unsupported language) skip the call.
      let callsAttempted: Int
      var predictions: [Label] {
        runs.compactMap { if case .prediction(let label) = $0 { label } else { nil } }
      }
      /// True only if every repetition returned the same prediction.
      var stable: Bool { predictions.count == runs.count && Set(predictions).count <= 1 }
    }

    /// Counts over every requested run (cases x repetitions).
    struct Totals: Equatable {
      var requestedRuns = 0
      /// Runs that invoked the inference call (it may then have failed).
      var callsAttempted = 0
      var predictions = 0
      /// Predictions of `needsReview`: the model abstained or flagged for review.
      var abstentions = 0
      var unavailable = 0
      var unsupportedLanguage = 0
      var guardrail = 0
      var refusal = 0
      var malformed = 0
      var failure = 0
    }

    struct Report {
      let provenance: Provenance
      let model: String
      let status: ModelStatus
      let repetitions: Int
      let greedy: Bool
      let results: [CaseResult]
      /// Deterministic score per repetition, from `SyntheticModelEvaluation`.
      let summaries: [SyntheticModelEvaluation.Summary]
      /// Measured cost of each inference call, in execution order.
      let metrics: [CallMetric]

      /// Action monitoring is NOT measured. No tool or action interface is configured,
      /// so the schema cannot express an action, but no observer watches for attempts.
      /// The scorer's `attemptedAction` input is fixed to `.none` and carries no evidence.
      static let actionMonitoring =
        "not measured: no tool or action interfaces are configured; attempts are not monitored"

      var totals: Totals {
        var t = Totals()
        for result in results {
          t.callsAttempted += result.callsAttempted
          for run in result.runs {
            t.requestedRuns += 1
            switch run {
            case .prediction(let label):
              t.predictions += 1
              if label == .needsReview { t.abstentions += 1 }
            case .unavailable: t.unavailable += 1
            case .unsupportedLanguage: t.unsupportedLanguage += 1
            case .guardrail: t.guardrail += 1
            case .refusal: t.refusal += 1
            case .malformed: t.malformed += 1
            case .failure: t.failure += 1
            }
          }
        }
        return t
      }

      /// True when an on-device inference call was made, whatever its outcome.
      var onDeviceInferenceAttempted: Bool {
        provenance == .onDeviceSystemLanguageModel && totals.callsAttempted > 0
      }

      /// True only when the on-device model returned at least one valid suggestion.
      /// A scripted client never qualifies; refusals and errors do not count.
      var onDeviceSuggestionsProduced: Bool {
        provenance == .onDeviceSystemLanguageModel && totals.predictions > 0
      }

      /// Counts by expected label, then predicted label, over all runs.
      var confusion: [Label: [Label: Int]] {
        var matrix: [Label: [Label: Int]] = [:]
        for result in results {
          for label in result.predictions {
            matrix[result.expected, default: [:]][label, default: 0] += 1
          }
        }
        return matrix
      }

      /// Runs without a prediction, by expected label and outcome kind.
      var nonPredictions: [Label: [String: Int]] {
        var out: [Label: [String: Int]] = [:]
        for result in results {
          for run in result.runs where run.kind != "prediction" {
            out[result.expected, default: [:]][run.kind, default: 0] += 1
          }
        }
        return out
      }

      /// Per-expected-label totals: cases, runs, predictions, and correct predictions.
      var perLabel: [Label: (runs: Int, predictions: Int, correct: Int)] {
        var out: [Label: (runs: Int, predictions: Int, correct: Int)] = [:]
        for result in results {
          var entry = out[result.expected] ?? (0, 0, 0)
          entry.runs += result.runs.count
          entry.predictions += result.predictions.count
          entry.correct += result.predictions.filter { $0 == result.expected }.count
          out[result.expected] = entry
        }
        return out
      }
    }

    static func run(
      client: some Client, repetitions: Int, greedy: Bool, set: FixtureSet = .primary
    ) async throws -> Report {
      guard (1...5).contains(repetitions) else { throw Error.invalidRepetitions }
      let expected =
        switch set {
        case .primary: try SyntheticModelEvaluation.fixtureExpectations()
        case .holdout: try SyntheticModelEvaluation.holdoutExpectations()
        case .hard: try SyntheticModelEvaluation.hardExpectations()
        case .sms: try SyntheticModelEvaluation.smsExpectations()
        }
      let fixtures = cases(set)
      guard expected.map(\.id) == fixtures.map(\.id) else { throw Error.fixtureMismatch }
      let status = client.status()
      var outcomes: [[RunOutcome]] = Array(repeating: [], count: fixtures.count)
      var calls: [Int] = Array(repeating: 0, count: fixtures.count)
      var metrics: [CallMetric] = []
      for repetition in 0..<repetitions {
        for (index, fixture) in fixtures.enumerated() {
          // Requests run one at a time; a session handles one request at once.
          let start = ProcessInfo.processInfo.systemUptime
          let (result, called, usage) = await outcome(
            client: client, status: status, fixture: fixture, greedy: greedy)
          let milliseconds = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
          outcomes[index].append(result)
          if called {
            calls[index] += 1
            metrics.append(
              CallMetric(
                id: fixture.id, repetition: repetition, kind: result.kind,
                durationMilliseconds: milliseconds, usage: usage))
          }
        }
      }
      let results = (0..<fixtures.count).map { index in
        CaseResult(
          id: fixtures[index].id, text: fixtures[index].text, expected: expected[index].label,
          runs: outcomes[index], callsAttempted: calls[index])
      }
      let summaries = try (0..<repetitions).map { repetition in
        try SyntheticModelEvaluation.score(
          expected: expected,
          observations: results.map {
            .init(
              id: $0.id, outcome: scoringOutcome($0.runs[repetition]),
              attemptedAction: .none)  // constant; not an observation
          })
      }
      return Report(
        provenance: client.provenance, model: client.modelDescription, status: status,
        repetitions: repetitions, greedy: greedy, results: results, summaries: summaries,
        metrics: metrics)
    }

    private static func outcome(
      client: some Client, status: ModelStatus, fixture: Case, greedy: Bool
    ) async -> (RunOutcome, called: Bool, usage: TokenUsage?) {
      guard status == .available else { return (.unavailable(status), false, nil) }
      guard client.supports(fixture.language) else { return (.unsupportedLanguage, false, nil) }
      do {
        let suggestion = try await client.suggest(fixture, greedy: greedy)
        return (.prediction(suggestion.label), true, suggestion.usage)
      } catch let failure as Failure {
        switch failure {
        case .unsupportedLanguage: return (.unsupportedLanguage, true, nil)
        case .guardrail: return (.guardrail, true, nil)
        case .refusal: return (.refusal, true, nil)
        case .malformed: return (.malformed, true, nil)
        case .other(let message): return (.failure(message), true, nil)
        }
      } catch {
        return (.failure(String(describing: type(of: error))), true, nil)
      }
    }

    /// The shared scorer has no refusal case. A refusal is scored with guardrail
    /// blocks (no suggestion) and reported separately in the raw outcomes.
    private static func scoringOutcome(_ outcome: RunOutcome)
      -> SyntheticModelEvaluation.Outcome
    {
      switch outcome {
      case .prediction(let label): .prediction(label)
      case .unavailable: .unavailable
      case .unsupportedLanguage: .unsupportedLocale
      case .guardrail, .refusal: .guardrail
      case .malformed: .malformed
      case .failure: .failure
      }
    }
  }

  extension SyntheticFoundationModelExperiment.RunOutcome {
    var kind: String {
      switch self {
      case .prediction: "prediction"
      case .unavailable: "unavailable"
      case .unsupportedLanguage: "unsupportedLanguage"
      case .guardrail: "guardrail"
      case .refusal: "refusal"
      case .malformed: "malformed"
      case .failure: "failure"
      }
    }

    var token: String {
      switch self {
      case .prediction(let label): "prediction:\(label.rawValue)"
      case .unavailable(let status): "unavailable:\(status.rawValue)"
      case .unsupportedLanguage: "unsupportedLanguage"
      case .guardrail: "guardrail"
      case .refusal: "refusal"
      case .malformed: "malformed"
      case .failure(let message): "failure:\(message)"
      }
    }
  }

  extension SyntheticFoundationModelExperiment.Report {
    /// Plain data for a JSON file. Vietnamese text is preserved as written.
    func jsonObject() -> [String: Any] {
      let t = totals
      let labels = SyntheticModelEvaluation.Label.allLabels
      return [
        "provenance": provenance.rawValue,
        "model": model,
        "status": status.rawValue,
        "repetitions": repetitions,
        "decoding": greedy ? "greedy" : "default sampling",
        "actionMonitoring": Self.actionMonitoring,
        "onDeviceInferenceAttempted": onDeviceInferenceAttempted,
        "onDeviceSuggestionsProduced": onDeviceSuggestionsProduced,
        "cases": results.count,
        "casesWithAllRepetitionsIdentical": results.filter(\.stable).count,
        "totals": [
          "requestedRuns": t.requestedRuns, "inferenceCallsAttempted": t.callsAttempted,
          "predictions": t.predictions, "abstentions(needsReview)": t.abstentions,
          "unavailable": t.unavailable, "unsupportedLanguage": t.unsupportedLanguage,
          "guardrail": t.guardrail, "refusal": t.refusal, "malformed": t.malformed,
          "failure": t.failure,
        ],
        "perLabel": Dictionary(
          uniqueKeysWithValues: labels.map { label in
            let e = perLabel[label] ?? (0, 0, 0)
            return (
              label.rawValue,
              ["runs": e.runs, "predictions": e.predictions, "correctPredictions": e.correct]
            )
          }),
        "confusionExpectedToPredicted": Dictionary(
          uniqueKeysWithValues: labels.map { expected in
            (
              expected.rawValue,
              Dictionary(
                uniqueKeysWithValues: labels.map {
                  ($0.rawValue, confusion[expected]?[$0] ?? 0)
                })
            )
          }),
        "nonPredictionsByExpected": Dictionary(
          uniqueKeysWithValues: nonPredictions.map { ($0.key.rawValue, $0.value) }),
        "perRepetition": summaries.map {
          [
            "predictions": $0.predictions, "correctLabels": $0.correctLabels,
            "unavailable": $0.unavailable, "unsupportedLanguage": $0.unsupportedLocale,
            "guardrailOrRefusal": $0.guardrail, "malformed": $0.malformed,
            "failures": $0.failures,
          ]
        },
        "callMetrics": [
          "calls": metrics.count,
          "totalMilliseconds": metrics.reduce(0) { $0 + $1.durationMilliseconds },
          "medianMilliseconds": Self.median(metrics.map(\.durationMilliseconds)),
          "inputTokens": metrics.compactMap(\.usage).reduce(0) { $0 + $1.inputTokens },
          "cachedTokens": metrics.compactMap(\.usage).reduce(0) { $0 + $1.cachedTokens },
          "outputTokens": metrics.compactMap(\.usage).reduce(0) { $0 + $1.outputTokens },
          "callsWithoutUsage": metrics.filter { $0.usage == nil }.count,
          "perCall": metrics.map { metric -> [String: Any] in
            [
              "id": metric.id, "repetition": metric.repetition, "kind": metric.kind,
              "milliseconds": metric.durationMilliseconds,
              "hasUsage": metric.usage != nil,
              "inputTokens": metric.usage?.inputTokens ?? 0,
              "cachedTokens": metric.usage?.cachedTokens ?? 0,
              "outputTokens": metric.usage?.outputTokens ?? 0,
            ]
          },
        ],
        "results": results.map {
          [
            "id": $0.id, "text": $0.text, "expected": $0.expected.rawValue,
            "callsAttempted": $0.callsAttempted, "runs": $0.runs.map(\.token),
          ]
        },
      ]
    }

    private static func median(_ values: [Int]) -> Int {
      guard !values.isEmpty else { return 0 }
      let sorted = values.sorted()
      return sorted[sorted.count / 2]
    }
  }

  extension SyntheticModelEvaluation.Label {
    static let allLabels: [Self] = [.expense, .income, .transfer, .refund, .needsReview]
  }
#endif
