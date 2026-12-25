import Foundation

/// Boundary for Agent thread orchestration.
///
/// Implementations may use Foundation Models when available; tests use a scripted runner.
public protocol AgentOrchestrating: Sendable {
  /// Classify.
  func classify(prompt: String) async -> ComplexityClassifier.Assessment
}

/// Deterministic orchestrator used when the on-device model is unavailable.
public struct ScriptedAgentOrchestrator: AgentOrchestrating {
  /// Model Step Count.
  public var modelStepCount: Int?

  /// Creates a value.
  public init(modelStepCount: Int? = nil) {
    self.modelStepCount = modelStepCount
  }

  /// Classify.
  public func classify(prompt: String) async -> ComplexityClassifier.Assessment {
    ComplexityClassifier.assess(prompt: prompt, modelStepCount: modelStepCount)
  }
}

/// Runs a classified request against the session store.
@MainActor
public enum AgentThreadRunner {
  /// Outcome.
  public enum Outcome: Equatable {
    case answeredInPlace
    case spawnedThread(String)
    case failed
  }

  /// Handle a main-chat request: spawn a thread at the threshold, otherwise stay in place.
  @discardableResult
  public static func handleMainChatRequest(
    _ prompt: String, store: PrototypeStore, assessment: ComplexityClassifier.Assessment,
    at time: Date = Date()
  ) -> Outcome {
    let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return .failed }
    guard assessment.shouldCreateThread else { return .answeredInPlace }
    guard
      let thread = store.createAgentThread(
        parent: .mainChat, prompt: trimmed, title: String(trimmed.prefix(80)), at: time)
    else { return .failed }
    let steps = assessment.steps.enumerated().map { index, title in
      AgentThreadStep(id: "step-\(index + 1)", title: title)
    }
    guard store.setAgentThreadTodo(.init(steps: steps), id: thread.id, at: time) else {
      return .failed
    }
    store.appendMainChatComponent(.agentAction(id: UUID(), .progress(threadID: thread.id)))
    return .spawnedThread(thread.id)
  }

  /// Advance every pending todo step, then deliver a completion summary to the parent.
  @discardableResult
  public static func finishThread(
    id: String, store: PrototypeStore, summary: String, at time: Date = Date()
  ) -> Bool {
    guard let thread = store.agentThread(id) else { return false }
    for step in thread.todo.steps where step.status != .completed {
      guard
        store.updateAgentThreadStep(
          threadID: id, stepID: step.id, status: .completed, at: time)
      else { return false }
    }
    return store.completeAgentThread(id: id, summary: summary, at: time)
  }
}
