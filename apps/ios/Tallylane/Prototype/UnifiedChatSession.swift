import Foundation

/// Session-only state for the unified Chat prototype.
///
/// It is not persisted or sent to a model.
public struct UnifiedChatSession {
  /// One user or assistant turn in the session-only chat.
  public struct Turn: Identifiable {
    /// Stable identifier.
    public let id: UUID
    /// Text.
    public let text: String
    /// Attachment.
    public let attachment: ChatContext?
  }

  /// Attachment Proposal.
  public enum AttachmentProposal: Equatable {
    case attached, unchanged, replacementRequiresConfirmation, invalid
  }

  /// Draft .
  public var draft = ""
  /// Attachment.
  public private(set) var attachment: ChatContext?
  /// Pending Replacement.
  public private(set) var pendingReplacement: ChatContext?
  /// Turns.
  public private(set) var turns: [Turn] = []
  /// Reactions.
  public private(set) var reactions: [UUID: Bool] = [:]

  /// Creates a value.
  public init() {}

  /// Propose Attachment.
  @discardableResult
  public mutating func proposeAttachment(_ context: ChatContext) -> AttachmentProposal {
    guard context != .general else { return .invalid }
    guard context != attachment else {
      // Re-proposing the current attachment withdraws any pending replacement.
      pendingReplacement = nil
      return .unchanged
    }
    guard attachment == nil else {
      pendingReplacement = context
      return .replacementRequiresConfirmation
    }
    attachment = context
    pendingReplacement = nil
    return .attached
  }

  /// Resolve Replacement.
  public mutating func resolveReplacement(accept: Bool) {
    guard let pendingReplacement else { return }
    if accept { attachment = pendingReplacement }
    self.pendingReplacement = nil
  }

  /// Remove Attachment.
  public mutating func removeAttachment() {
    attachment = nil
    pendingReplacement = nil
  }

  /// Clear History.
  public mutating func clearHistory() {
    turns.removeAll()
    reactions.removeAll()
  }

  /// Toggle Reaction.
  public mutating func toggleReaction(_ helpful: Bool, to messageID: UUID) {
    reactions[messageID] = reactions[messageID] == helpful ? nil : helpful
  }

  /// A pending replacement must be resolved explicitly before sending.
  @discardableResult
  public mutating func send() -> Bool {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard pendingReplacement == nil, !text.isEmpty, text.count <= 2_000 else { return false }
    turns.append(Turn(id: UUID(), text: text, attachment: attachment))
    draft = ""
    attachment = nil
    return true
  }
}
