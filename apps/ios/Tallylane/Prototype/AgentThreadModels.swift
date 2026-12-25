import Foundation

/// Parent conversation that owns an Agent thread.
public enum AgentThreadParent: Hashable, Sendable {
  case mainChat
  case automation(String)
}

/// Lifecycle of an Agent thread.
public enum AgentThreadStatus: String, CaseIterable, Codable, Sendable {
  case working
  case waitingForUser
  case readyForReview
  case completed
  case failed
  case cancelled

  /// Terminal statuses cannot accept further todo or completion updates.
  public var isTerminal: Bool {
    switch self {
    case .completed, .failed, .cancelled: true
    case .working, .waitingForUser, .readyForReview: false
    }
  }
}

/// One todo step inside an Agent thread.
public struct AgentThreadStep: Identifiable, Equatable, Sendable {
  /// Status.
  public enum Status: String, Equatable, Sendable {
    case pending
    case inProgress
    case completed
    case failed
  }

  /// Stable identifier.
  public let id: String
  /// Title.
  public var title: String
  /// Status.
  public var status: Status

  /// Creates a value.
  public init(id: String, title: String, status: Status = .pending) {
    self.id = id
    self.title = title
    self.status = status
  }
}

/// Ordered todo list for an Agent thread.
public struct AgentThreadTodo: Equatable, Sendable {
  /// Steps.
  public var steps: [AgentThreadStep]

  /// Creates a value.
  public init(steps: [AgentThreadStep] = []) {
    self.steps = steps
  }
}

/// Bindable item kinds.
///
/// Each thread may bind at most three items of each kind.
public enum ThreadBindingKind: String, CaseIterable, Sendable {
  case work
  case inbox
  case artifact
}

/// Lookup association between an Agent thread and one bindable item.
public enum ThreadBinding: Hashable, Sendable {
  case work(String)
  case inbox(String)
  case artifact(UUID)

  /// Kind.
  public var kind: ThreadBindingKind {
    switch self {
    case .work: .work
    case .inbox: .inbox
    case .artifact: .artifact
    }
  }

  /// Stable item identifier used for lookup.
  public var itemID: String {
    switch self {
    case .work(let id), .inbox(let id): id
    case .artifact(let id): id.uuidString
    }
  }

  /// Default conversation context seeded from this binding, when the kind supports it.
  public var chatContext: ChatContext? {
    switch self {
    case .work(let id): .work(id)
    case .inbox(let id): .inbox(id)
    case .artifact: nil
    }
  }
}

/// Whether a bound item can still be opened.
public enum BoundItemAvailability: Equatable, Sendable {
  case available
  case unavailable
}

/// One binding plus its current lookup availability.
public struct ThreadBindingRecord: Equatable, Sendable {
  /// Binding.
  public let binding: ThreadBinding
  /// Availability.
  public var availability: BoundItemAvailability
  /// Bound At.
  public let boundAt: Date

  /// Creates a value.
  public init(binding: ThreadBinding, availability: BoundItemAvailability, boundAt: Date) {
    self.binding = binding
    self.availability = availability
    self.boundAt = boundAt
  }
}

/// Result of attempting to bind an item to a thread.
public enum ThreadBindResult: Equatable, Sendable {
  case bound
  case alreadyBound
  case limitReached
  case unavailable
  case missingThread
}

/// Default context attached to a thread, independent of lookup bindings.
public enum ThreadDefaultContext: Hashable, Sendable {
  case work(String)
  case inbox(String)
  case artifact(UUID)

  /// Binding that this context was seeded from.
  public var binding: ThreadBinding {
    switch self {
    case .work(let id): .work(id)
    case .inbox(let id): .inbox(id)
    case .artifact(let id): .artifact(id)
    }
  }

  /// Chat attachment used when the bound kind already has a Chat context.
  public var chatContext: ChatContext? {
    binding.chatContext
  }

  /// Creates a value.
  public init(_ binding: ThreadBinding) {
    switch binding {
    case .work(let id): self = .work(id)
    case .inbox(let id): self = .inbox(id)
    case .artifact(let id): self = .artifact(id)
    }
  }
}

/// Compact list representation of an Agent thread.
public struct AgentThreadSummary: Identifiable, Equatable, Sendable {
  /// Stable identifier.
  public let id: String
  /// Parent.
  public let parent: AgentThreadParent
  /// Title.
  public let title: String
  /// Status.
  public let status: AgentThreadStatus
  /// Updated At.
  public let updatedAt: Date
}

/// Summary delivered to the parent conversation when a thread completes.
public struct AgentThreadCompletion: Identifiable, Equatable, Sendable {
  /// Thread ID.
  public let threadID: String
  /// Parent.
  public let parent: AgentThreadParent
  /// Summary.
  public let summary: String
  /// Delivered At.
  public let deliveredAt: Date
  /// Stable identifier.
  public var id: String { threadID }
}

/// Session-only Agent thread: a real child conversation.
public struct AgentThread: Identifiable {
  /// Maximum bound items of each kind.
  public static let bindingLimitPerKind = 3

  /// Stable identifier.
  public let id: String
  /// Parent.
  public let parent: AgentThreadParent
  /// Title.
  public internal(set) var title: String
  /// Prompt.
  public let prompt: String
  /// Status.
  public internal(set) var status: AgentThreadStatus
  /// Todo.
  public internal(set) var todo: AgentThreadTodo
  /// Bindings.
  public internal(set) var bindings: [ThreadBindingRecord]
  /// Default Context.
  public internal(set) var defaultContext: ThreadDefaultContext?
  /// Messages.
  public internal(set) var messages: [PrototypeMessage]
  /// Components.
  public internal(set) var components: [ConversationComponent]
  /// Session.
  public var session: UnifiedChatSession
  /// Created At.
  public let createdAt: Date
  /// Updated At.
  public internal(set) var updatedAt: Date
  /// Completion Summary.
  public internal(set) var completionSummary: String?

  /// Creates a value.
  public init(
    id: String, parent: AgentThreadParent, title: String, prompt: String, createdAt: Date
  ) {
    self.id = id
    self.parent = parent
    self.title = title
    self.prompt = prompt
    status = .working
    todo = AgentThreadTodo()
    bindings = []
    defaultContext = nil
    messages = []
    components = []
    session = UnifiedChatSession()
    self.createdAt = createdAt
    updatedAt = createdAt
    completionSummary = nil
  }

  /// Bindings of one kind.
  public func bindings(of kind: ThreadBindingKind) -> [ThreadBindingRecord] {
    bindings.filter { $0.binding.kind == kind }
  }

  /// Summary.
  public var summary: AgentThreadSummary {
    AgentThreadSummary(
      id: id, parent: parent, title: title, status: status, updatedAt: updatedAt)
  }
}

/// Typed deep link from a response to a Tallylane item, Artifact, source, or web page.
public enum DeepLink: Hashable, Sendable {
  case work(String)
  case inbox(String)
  case artifact(UUID)
  case source(String)
  case web(URL)
}

/// Resolution of a deep link against current session state.
public enum DeepLinkResolution: Equatable, Sendable {
  case available(DeepLink)
  case unavailable(DeepLink)
  case invalid
}
