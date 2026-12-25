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
