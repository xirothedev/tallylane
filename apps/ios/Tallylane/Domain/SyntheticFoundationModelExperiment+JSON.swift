#if DEBUG
  import Foundation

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
    /// Plain data for a JSON file.
    ///
    /// Vietnamese text is preserved as written.
    func jsonObject() -> [String: Any] {
      var object = headerObject()
      object["totals"] = totalsObject()
      object["perLabel"] = perLabelObject()
      object["confusionExpectedToPredicted"] = confusionObject()
      object["nonPredictionsByExpected"] = Dictionary(
        uniqueKeysWithValues: nonPredictions.map { ($0.key.rawValue, $0.value) })
      object["perRepetition"] = perRepetitionObject()
      object["callMetrics"] = callMetricsObject()
      object["results"] = resultsObject()
      return object
    }

    private func headerObject() -> [String: Any] {
      [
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
      ]
    }

    private func totalsObject() -> [String: Any] {
      let summary = totals
      return [
        "requestedRuns": summary.requestedRuns, "inferenceCallsAttempted": summary.callsAttempted,
        "predictions": summary.predictions, "abstentions(needsReview)": summary.abstentions,
        "unavailable": summary.unavailable, "unsupportedLanguage": summary.unsupportedLanguage,
        "guardrail": summary.guardrail, "refusal": summary.refusal,
        "malformed": summary.malformed,
        "failure": summary.failure,
      ]
    }

    private func perLabelObject() -> [String: Any] {
      let labels = SyntheticModelEvaluation.Label.allLabels
      return Dictionary(
        uniqueKeysWithValues: labels.map { label in
          let counts = perLabel[label] ?? SyntheticFoundationModelExperiment.LabelCounts()
          return (
            label.rawValue,
            [
              "runs": counts.runs, "predictions": counts.predictions,
              "correctPredictions": counts.correct,
            ]
          )
        })
    }

    private func confusionObject() -> [String: Any] {
      let labels = SyntheticModelEvaluation.Label.allLabels
      return Dictionary(
        uniqueKeysWithValues: labels.map { expected in
          (
            expected.rawValue,
            Dictionary(
              uniqueKeysWithValues: labels.map {
                ($0.rawValue, confusion[expected]?[$0] ?? 0)
              })
          )
        })
    }

    private func perRepetitionObject() -> [[String: Any]] {
      summaries.map {
        [
          "predictions": $0.predictions, "correctLabels": $0.correctLabels,
          "unavailable": $0.unavailable, "unsupportedLanguage": $0.unsupportedLocale,
          "guardrailOrRefusal": $0.guardrail, "malformed": $0.malformed,
          "failures": $0.failures,
        ]
      }
    }

    private func callMetricsObject() -> [String: Any] {
      [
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
      ]
    }

    private func resultsObject() -> [[String: Any]] {
      results.map {
        [
          "id": $0.id, "text": $0.text, "expected": $0.expected.rawValue,
          "callsAttempted": $0.callsAttempted, "runs": $0.runs.map(\.token),
        ]
      }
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
