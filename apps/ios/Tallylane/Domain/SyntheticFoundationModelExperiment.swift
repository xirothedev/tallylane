#if DEBUG
  import Foundation

  /// DEBUG-only experiment: may a model *suggest* a label for each invented case in
  /// `SyntheticDailyFeed.fixtures`?
  ///
  /// This file imports no model framework and has no model-provider code. It accepts only the fixed
  /// fixtures (no caller-supplied text, file, or record), never receives expected labels, amounts,
  /// or confirmation flags, and has no way to write a record, activate an Automation, total money,
  /// contact a service, schedule work, or notify. A suggestion is data for a person to review;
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

    /// Where an outcome came from.
    ///
    /// Only `.onDeviceSystemLanguageModel` is inference.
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

    /// Why one request produced no suggestion.
    ///
    /// Unsupported language and refusals are not generic failures.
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

    /// Token accounting for one model call.
    ///
    /// Counts come from the framework, not estimates.
    struct TokenUsage: Equatable, Sendable {
      var inputTokens: Int
      var cachedTokens: Int
      var outputTokens: Int
    }

    /// Measured cost of one inference call.
    ///
    /// Gated runs that never call the model produce no metric.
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

    /// One invented case.
    ///
    /// The initializer is private, so only `cases` creates them. It carries narrative text and a
    /// language tag only.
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
          let attempt = await outcome(
            client: client, status: status, fixture: fixture, greedy: greedy)
          let milliseconds = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
          outcomes[index].append(attempt.result)
          if attempt.called {
            calls[index] += 1
            metrics.append(
              CallMetric(
                id: fixture.id, repetition: repetition, kind: attempt.result.kind,
                durationMilliseconds: milliseconds, usage: attempt.usage))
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

    private struct Attempt {
      var result: RunOutcome
      var called: Bool
      var usage: TokenUsage?
    }

    private static func outcome(
      client: some Client, status: ModelStatus, fixture: Case, greedy: Bool
    ) async -> Attempt {
      guard status == .available else {
        return Attempt(result: .unavailable(status), called: false, usage: nil)
      }
      guard client.supports(fixture.language) else {
        return Attempt(result: .unsupportedLanguage, called: false, usage: nil)
      }
      do {
        let suggestion = try await client.suggest(fixture, greedy: greedy)
        return Attempt(result: .prediction(suggestion.label), called: true, usage: suggestion.usage)
      } catch let failure as Failure {
        switch failure {
        case .unsupportedLanguage:
          return Attempt(result: .unsupportedLanguage, called: true, usage: nil)
        case .guardrail: return Attempt(result: .guardrail, called: true, usage: nil)
        case .refusal: return Attempt(result: .refusal, called: true, usage: nil)
        case .malformed: return Attempt(result: .malformed, called: true, usage: nil)
        case .other(let message):
          return Attempt(result: .failure(message), called: true, usage: nil)
        }
      } catch {
        return Attempt(
          result: .failure(String(describing: type(of: error))), called: true, usage: nil)
      }
    }

    /// The shared scorer has no refusal case.
    ///
    /// A refusal is scored with guardrail blocks (no suggestion) and reported separately in the raw
    /// outcomes.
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
#endif
