import Foundation

/// Delivery class of agent-initiated output, from ADR 0011.
///
/// It decides where an item goes, not whether the user has seen it.
public enum ProactiveTriggerClass: String, Equatable, Sendable {
  case urgent
  case decision
  case progress
  case automationResult

  /// Where a trigger goes and how soon, decided once per class.
  public struct Delivery: Equatable, Sendable {
    /// Queues In Main Chat.
    public let queuesInMainChat: Bool
    /// Priority.
    public let priority: ConversationQueue.Priority
  }

  /// Delivery.
  public var delivery: Delivery {
    switch self {
    case .urgent: Delivery(queuesInMainChat: true, priority: .urgent)
    case .decision: Delivery(queuesInMainChat: false, priority: .normal)
    case .progress: Delivery(queuesInMainChat: true, priority: .progress)
    case .automationResult: Delivery(queuesInMainChat: false, priority: .normal)
    }
  }

  /// Urgent and progress items enter the main Chat queue; they never interrupt active work.
  public var queuesInMainChat: Bool { delivery.queuesInMainChat }

  /// Without content: an Automation result alone does not create an Inbox item.
  public var createsInboxItem: Bool { createsInboxItem(hasFinding: false) }

  /// Urgent matters and decisions always create an Inbox item; an Automation result creates one
  /// only when it contains a finding.
  public func createsInboxItem(hasFinding: Bool) -> Bool {
    switch self {
    case .urgent, .decision: true
    case .progress: false
    case .automationResult: hasFinding
    }
  }

  /// Priority.
  public var priority: ConversationQueue.Priority { delivery.priority }
}
