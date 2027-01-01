import Foundation
import Observation

extension PrototypeStore {
  /// Automation Messages.
  public func automationMessages(id: String) -> [PrototypeMessage] {
    guard item(id)?.section == .automations else { return [] }
    return automationChats[id]?.messages ?? []
  }

  /// Automation Draft.
  public func automationDraft(id: String) -> String {
    guard item(id)?.section == .automations else { return "" }
    return automationChats[id]?.session.draft ?? ""
  }

  /// Automation Session.
  public func automationSession(id: String) -> UnifiedChatSession? {
    guard item(id)?.section == .automations else { return nil }
    return automationChats[id]?.session ?? UnifiedChatSession()
  }

  /// Propose Automation Attachment.
  @discardableResult
  public func proposeAutomationAttachment(
    _ context: ChatContext, id: String
  ) -> UnifiedChatSession.AttachmentProposal {
    guard item(id)?.section == .automations, chatContextAvailable(context) else { return .invalid }
    var chat = automationChats[id] ?? AutomationChat()
    let result = chat.session.proposeAttachment(context)
    automationChats[id] = chat
    return result
  }

  /// Resolve Automation Attachment.
  public func resolveAutomationAttachment(accept: Bool, id: String) {
    guard item(id)?.section == .automations, var chat = automationChats[id] else { return }
    chat.session.resolveReplacement(accept: accept)
    automationChats[id] = chat
  }

  /// Remove Automation Attachment.
  public func removeAutomationAttachment(id: String) {
    guard item(id)?.section == .automations, var chat = automationChats[id] else { return }
    chat.session.removeAttachment()
    automationChats[id] = chat
  }

  /// Deletes the Automation and its conversation, retaining only reference metadata.
  @discardableResult
  public func deleteAutomation(id: String, at time: Date = Date()) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations
    else { return false }
    let item = work[index]
    // The conversation goes only once the server has accepted the deletion.
    let discardConversation: @MainActor () -> Void = {
      self.automationChats[id] = nil
      self.automationThreadCompletions[id] = nil
      self.removeThreads(ownedBy: .automation(id))
    }
    guard
      removeAutomation(
        id, onStored: discardConversation, onRefused: { self.deletedAutomations[id] = nil })
    else { return false }
    deletedAutomations[id] = AutomationReference(
      id: id, titleKey: item.titleKey, customTitle: item.customTitle, deletedAt: time)
    work.remove(at: index)
    return true
  }

  /// Automation Reference.
  public func automationReference(id: String) -> AutomationReference? {
    deletedAutomations[id]
  }

  /// Automation Attachment Available.
  public func automationAttachmentAvailable(id: String) -> Bool {
    guard let session = automationSession(id: id) else { return false }
    guard let attachment = session.attachment else { return true }
    return chatContextAvailable(attachment)
  }

  /// Set Automation Draft.
  public func setAutomationDraft(_ value: String, id: String) {
    guard item(id)?.section == .automations else { return }
    var chat = automationChats[id] ?? AutomationChat()
    chat.session.draft = value
    automationChats[id] = chat
  }

  /// React.
  public func react(_ helpful: Bool, to messageID: UUID, automationID: String?) {
    if let automationID {
      guard var chat = automationChats[automationID],
        chat.messages.contains(where: { $0.id == messageID })
      else { return }
      chat.session.toggleReaction(helpful, to: messageID)
      automationChats[automationID] = chat
    } else if messages.contains(where: { $0.id == messageID }) {
      chatSession.toggleReaction(helpful, to: messageID)
    }
  }

  /// Send Automation.
  @discardableResult
  public func sendAutomation(_ text: String, id: String, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive, item(id)?.section == .automations else { return false }
    guard scenario != .failure else {
      feedbackKey = "chat.failed"
      return false
    }
    guard automationAttachmentAvailable(id: id) else {
      feedbackKey = "chat.attachment.unavailable"
      return false
    }
    guard text.trimmingCharacters(in: .whitespacesAndNewlines).count <= 2_000 else {
      feedbackKey = "chat.tooLong"
      return false
    }
    var chat = automationChats[id] ?? AutomationChat()
    let priorDraft = chat.session.draft
    chat.session.draft = text
    guard chat.session.send(), let turn = chat.session.turns.last else { return false }
    if priorDraft != text { chat.session.draft = priorDraft }
    if let recap = chat.sections.recordExchange(turn.text, at: time) {
      chat.messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    chat.messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    chat.messages.append(.init(content: .automationReply, attachment: nil))
    automationChats[id] = chat
    feedbackKey = nil
    return true
  }
}
