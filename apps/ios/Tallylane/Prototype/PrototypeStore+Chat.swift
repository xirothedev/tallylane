import Foundation
import Observation

extension PrototypeStore {
  /// Clear Main Chat History.
  public func clearMainChatHistory() {
    messages.removeAll()
    mainChatComponents.removeAll()
    mainChatThreadCompletions.removeAll()
    removeThreads(ownedBy: .mainChat)
    chatSession.clearHistory()
    mainSections = ConversationSections()
    questionFlow = nil
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
  }

  #if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
    /// Run Code Mode Sample.
    @discardableResult
    public func runCodeModeSample(at time: Date = Date()) -> Bool {
      guard !chatCompositionActive, scenario != .failure else { return false }
      let source = """
        const records = JSON.parse(tool("list", "{}")).records;
        const value = JSON.parse(tool("sum", JSON.stringify({ids: records.map(r => r.id)}))).total;
        tool("show_total", "{}");
        value;
        """
      guard
        case .accepted(_, _, let components, _) = SyntheticCodeRuntime.run(
          source, grants: [.list, .sum, .showTotal]), components.count == 1,
        let component = components.first
      else { return false }
      if let recap = mainSections.beginAgentActivity(at: time) {
        messages.append(.init(content: .sectionRecap(recap), attachment: nil))
      }
      messages.append(.init(content: .codeSampleTotal(component), attachment: nil))
      return true
    }
  #endif

  /// Visit Main Chat.
  @discardableResult
  public func visitMainChat(at time: Date = Date(), calendar: Calendar = .current) -> Bool {
    guard !chatCompositionActive else { return false }
    if let preferences, let preferencesDomain,
      let stored = preferences.persistentDomain(forName: preferencesDomain)?[Self.greetingKey]
        as? Date
    {
      visits.restoreLastGreeting(stored)
    }
    guard let greeting = visits.visit(at: time, calendar: calendar) else { return false }
    if greeting.kind == .day || greeting.kind == .dayAndUnfinished,
      let preferences, let preferencesDomain, !preferencesDomain.isEmpty
    {
      preferences.set(time, forKey: Self.greetingKey)
    }
    if let recap = mainSections.beginAgentActivity(at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .greeting(greeting), attachment: nil))
    return true
  }
  /// Propose Chat Attachment.
  @discardableResult
  public func proposeChatAttachment(_ context: ChatContext) -> UnifiedChatSession.AttachmentProposal
  {
    guard chatContextAvailable(context) else { return .invalid }
    return chatSession.proposeAttachment(context)
  }

  func chatContextAvailable(_ context: ChatContext) -> Bool {
    switch context {
    case .general: return false
    case .work(let id): return item(id) != nil
    case .inbox(let id): return inboxItem(id) != nil
    }
  }

  /// Resolve Chat Attachment Replacement.
  public func resolveChatAttachmentReplacement(accept: Bool) {
    chatSession.resolveReplacement(accept: accept)
  }

  /// Remove Chat Attachment.
  public func removeChatAttachment() { chatSession.removeAttachment() }

  /// Chat Attachment Available.
  public var chatAttachmentAvailable: Bool {
    guard let context = chatSession.attachment else { return true }
    return chatContextAvailable(context)
  }

  /// Set Chat Composition Active.
  public func setChatCompositionActive(_ active: Bool) { chatCompositionActive = active }

  /// Notify Chat Composition Blocks Navigation.
  public func notifyChatCompositionBlocksNavigation() {
    feedbackKey = "chat.composition.pendingContextSwitch"
  }
  /// Send a main-chat request, spawning an Agent thread when the request needs three or more steps.
  public func sendMainChatRequest(
    _ text: String, assessment: ComplexityClassifier.Assessment? = nil, at time: Date = Date()
  ) -> Bool {
    let assessment = assessment ?? ComplexityClassifier.assess(prompt: text)
    guard assessment.shouldCreateThread else { return send(text, at: time) }
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    guard trimmed.count <= 2_000 else {
      feedbackKey = "chat.tooLong"
      return false
    }
    guard scenario != .failure else {
      feedbackKey = "chat.failed"
      return false
    }
    guard chatAttachmentAvailable else {
      feedbackKey = "chat.attachment.unavailable"
      return false
    }
    let priorDraft = chatSession.draft
    chatSession.draft = text
    guard chatSession.send(), let turn = chatSession.turns.last else {
      chatSession.draft = priorDraft
      return false
    }
    if priorDraft != text { chatSession.draft = priorDraft }
    if let recap = mainSections.recordExchange(turn.text, at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    let outcome = AgentThreadRunner.handleMainChatRequest(
      turn.text, store: self, assessment: assessment, at: time)
    feedbackKey = nil
    if case .failed = outcome { return false }
    return true
  }

  /// Send.
  public func send(_ text: String, at time: Date = Date()) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    guard trimmed.count <= 2_000 else {
      feedbackKey = "chat.tooLong"
      return false
    }
    guard scenario != .failure else {
      feedbackKey = "chat.failed"
      return false
    }
    guard chatAttachmentAvailable else {
      feedbackKey = "chat.attachment.unavailable"
      return false
    }
    // A sample prompt must not discard a different unfinished draft.
    let priorDraft = chatSession.draft
    chatSession.draft = text
    guard chatSession.send(), let turn = chatSession.turns.last else {
      chatSession.draft = priorDraft
      return false
    }
    if priorDraft != text { chatSession.draft = priorDraft }
    if let recap = mainSections.recordExchange(turn.text, at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    messages.append(.init(content: .sampleReply, attachment: nil))
    if item("chat-draft") == nil, deletedAutomations["chat-draft"] == nil {
      work.append(
        .init(
          id: "chat-draft", section: .automations, titleKey: "fixture.chat.title",
          summaryKey: "fixture.chat.summary", status: .draft,
          sourceIDs: PrototypeFixtures.rentSources))
    }
    feedbackKey = nil
    return true
  }

}
