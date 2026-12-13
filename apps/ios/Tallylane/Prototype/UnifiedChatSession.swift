import Foundation

/// Session-only state for the unified Chat prototype. It is not persisted or sent to a model.
public struct UnifiedChatSession {
  public struct Turn: Identifiable {
    public let id: UUID
    public let text: String
    public let attachment: ChatContext?
  }

  public enum AttachmentProposal: Equatable {
    case attached, unchanged, replacementRequiresConfirmation, invalid
  }

  public var draft = ""
  public private(set) var attachment: ChatContext?
  public private(set) var pendingReplacement: ChatContext?
  public private(set) var turns: [Turn] = []
  public private(set) var reactions: [UUID: Bool] = [:]

  public init() {}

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

  public mutating func resolveReplacement(accept: Bool) {
    guard let pendingReplacement else { return }
    if accept { attachment = pendingReplacement }
    self.pendingReplacement = nil
  }

  public mutating func removeAttachment() {
    attachment = nil
    pendingReplacement = nil
  }

  public mutating func clearHistory() {
    turns.removeAll()
    reactions.removeAll()
  }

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
