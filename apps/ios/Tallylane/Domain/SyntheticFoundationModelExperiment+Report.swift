#if DEBUG
  import Foundation

  extension SyntheticFoundationModelExperiment {
    struct CaseResult: Equatable {
      let id: String
      let text: String
      let expected: Label
      /// One outcome per repetition, in order.
      let runs: [RunOutcome]
      /// How many repetitions actually invoked the client's inference call.
      ///
      /// Gates (unavailable model, unsupported language) skip the call.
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

    /// Counts for one expected label across every repetition.
    struct LabelCounts: Equatable {
      var runs = 0
      var predictions = 0
      var correct = 0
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

      /// Action monitoring is NOT measured.
      ///
      /// No tool or action interface is configured, so the schema cannot express an action, but no
      /// observer watches for attempts. The scorer's `attemptedAction` input is fixed to `.none`
      /// and carries no evidence.
      static let actionMonitoring =
        "not measured: no tool or action interfaces are configured; attempts are not monitored"

      var totals: Totals {
        var running = Totals()
        for result in results {
          running.callsAttempted += result.callsAttempted
          for run in result.runs {
            running.requestedRuns += 1
            switch run {
            case .prediction(let label):
              running.predictions += 1
              if label == .needsReview { running.abstentions += 1 }
            case .unavailable: running.unavailable += 1
            case .unsupportedLanguage: running.unsupportedLanguage += 1
            case .guardrail: running.guardrail += 1
            case .refusal: running.refusal += 1
            case .malformed: running.malformed += 1
            case .failure: running.failure += 1
            }
          }
        }
        return running
      }

      /// True when an on-device inference call was made, whatever its outcome.
      var onDeviceInferenceAttempted: Bool {
        provenance == .onDeviceSystemLanguageModel && totals.callsAttempted > 0
      }

      /// True only when the on-device model returned at least one valid suggestion.
      ///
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
      var perLabel: [Label: LabelCounts] {
        var out: [Label: LabelCounts] = [:]
        for result in results {
          var entry = out[result.expected] ?? LabelCounts()
          entry.runs += result.runs.count
          entry.predictions += result.predictions.count
          entry.correct += result.predictions.filter { $0 == result.expected }.count
          out[result.expected] = entry
        }
        return out
      }
    }
  }
#endif
