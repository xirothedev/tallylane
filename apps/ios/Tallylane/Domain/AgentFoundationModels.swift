import Foundation
import FoundationModels
import TallylanePrototype

/// On-device Foundation Models classifier used when the system model is available.
enum AgentFoundationModels {
  /// Availability for the current locale.
  nonisolated static func isAvailable(in locale: Locale) -> Bool {
    guard #available(iOS 26.0, *) else { return false }
    let model = SystemLanguageModel.default
    return model.isAvailable && model.supportsLocale(locale)
  }

  /// Asks the model for a step count, then lets deterministic validation decide.
  static func classify(prompt: String, in locale: Locale) async
    -> ComplexityClassifier.Assessment
  {
    guard #available(iOS 26.0, *), isAvailable(in: locale) else {
      return ComplexityClassifier.assess(prompt: prompt)
    }
    let session = LanguageModelSession(
      instructions: """
        Count the distinct work steps in the user's request.
        A step is one unit such as gathering sources, comparing, calculating,
        creating an Artifact, asking for approval, or summarizing.
        Reply with only an integer. Do not approve, schedule, or invent amounts.
        """)
    do {
      let reply = try await session.respond(to: prompt, generating: StepCount.self).content
      return ComplexityClassifier.assess(prompt: prompt, modelStepCount: reply.count)
    } catch {
      return ComplexityClassifier.assess(prompt: prompt)
    }
  }

  /// Asks the on-device model for a short thread summary.
  ///
  /// Returns nil when inference fails.
  static func summarizeThread(prompt: String, reply: String, in locale: Locale) async -> String? {
    guard #available(iOS 26.0, *), isAvailable(in: locale) else { return nil }
    let session = LanguageModelSession(
      instructions: """
        Summarize the Agent thread for the parent conversation in the speaker's language.
        Use one or two short sentences. Do not invent amounts, approvals, or completed work \
        that the reply does not state. Do not claim a financial figure changed.
        """)
    do {
      let text = try await session.respond(
        to: """
          Thread request: \(prompt)
          Latest reply: \(reply)
          """
      ).content
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty, trimmed.count <= 280 else { return nil }
      return trimmed
    } catch {
      return nil
    }
  }

  @available(iOS 26.0, *)
  @Generable
  fileprivate struct StepCount {
    var count: Int
  }
}

/// Foundation Models orchestrator with a deterministic fallback.
struct FoundationModelsAgentOrchestrator: AgentOrchestrating {
  /// Locale.
  var locale: Locale

  /// Classify.
  func classify(prompt: String) async -> ComplexityClassifier.Assessment {
    await AgentFoundationModels.classify(prompt: prompt, in: locale)
  }
}
