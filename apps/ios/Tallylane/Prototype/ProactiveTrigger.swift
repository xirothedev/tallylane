import Foundation

/// Delivery class of agent-initiated output, from ADR 0011. It decides where an item goes,
/// not whether the user has seen it.
public enum ProactiveTriggerClass: String, Equatable, Sendable {
  case urgent
  case decision
  case progress
  case automationResult

  /// Urgent and progress items enter the main Chat queue; they never interrupt active work.
  public var queuesInMainChat: Bool {
    switch self {
    case .urgent, .progress: true
    case .decision, .automationResult: false
    }
  }

  /// Findings that need a decision, and urgent matters, always have a linked Inbox item.
  public var createsInboxItem: Bool {
    switch self {
    case .urgent, .decision: true
    case .progress, .automationResult: false
    }
  }

  public var priority: ConversationQueue.Priority {
    switch self {
    case .urgent: .urgent
    case .decision, .automationResult: .normal
    case .progress: .progress
    }
  }
}
