import Foundation

/// Assistant-authored standalone card in a conversation timeline.
public enum AgentAction: Equatable, Sendable {
  case automationDraft(id: String)
  case automationIntake(question: String)
  case progress(threadID: String)
  case context(ThreadBinding)
  case connector(name: String, available: Bool)
  case skill(title: String)
  case suggestion(title: String)
}

/// Standalone conversation item that is neither a user message nor composer chrome.
public enum ConversationComponent: Identifiable, Equatable, Sendable {
  case agentAction(id: UUID, AgentAction)
  case askUserQuestion(id: UUID)

  /// Stable identifier.
  public var id: UUID {
    switch self {
    case .agentAction(let id, _), .askUserQuestion(let id): id
    }
  }

  /// Standalone connector card for the conversation timeline.
  public static func connector(name: String, available: Bool) -> ConversationComponent {
    .agentAction(id: UUID(), .connector(name: name, available: available))
  }

  /// Standalone skill card selected from a linked connector.
  public static func skill(title: String) -> ConversationComponent {
    .agentAction(id: UUID(), .skill(title: title))
  }
}

/// One item in a conversation timeline: a message bubble or a standalone component.
public enum ConversationTimelineItem: Identifiable {
  case message(PrototypeMessage)
  case component(ConversationComponent)

  /// Stable identifier.
  public var id: UUID {
    switch self {
    case .message(let message): message.id
    case .component(let component): component.id
    }
  }
}

/// Compatibility adapter that keeps existing `PrototypeMessage` cases while the
/// timeline also stores standalone components separately.
public enum ConversationTimeline {
  /// Message Items.
  public static func items(from messages: [PrototypeMessage]) -> [ConversationTimelineItem] {
    messages.map { .message($0) }
  }

  /// Merged timeline that preserves message order and appends standalone components.
  public static func merged(
    messages: [PrototypeMessage], components: [ConversationComponent]
  ) -> [ConversationTimelineItem] {
    items(from: messages) + components.map { .component($0) }
  }

  /// Maps a legacy message case onto a conversation component when it is not a bubble.
  public static func component(from message: PrototypeMessage) -> ConversationComponent? {
    switch message.content {
    case .automationDraft(let id):
      .agentAction(id: message.id, .automationDraft(id: id))
    case .automationIntakeQuestion(let question):
      .agentAction(id: message.id, .automationIntake(question: question))
    case .questionAnswers:
      .askUserQuestion(id: message.id)
    default:
      nil
    }
  }
}
