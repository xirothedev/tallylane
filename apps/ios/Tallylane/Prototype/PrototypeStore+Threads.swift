import Foundation
import Observation

extension PrototypeStore {
  /// Creates a child Agent thread owned by the main chat or an Automation conversation.
  @discardableResult
  public func createAgentThread(
    parent: AgentThreadParent, prompt: String, title: String? = nil, at time: Date = Date()
  ) -> AgentThread? {
    let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 2_000 else { return nil }
    switch parent {
    case .mainChat:
      break
    case .automation(let id):
      guard item(id)?.section == .automations else { return nil }
    }
    let resolvedTitle =
      (title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
        $0.isEmpty ? nil : $0
      } ?? String(trimmed.prefix(80))
    let thread = AgentThread(
      id: UUID().uuidString, parent: parent, title: resolvedTitle, prompt: trimmed, createdAt: time)
    agentThreads[thread.id] = thread
    threadOrder.append(thread.id)
    return thread
  }

  /// Drops a thread that was created for a send that then failed.
  public func discardAgentThread(_ id: String) {
    agentThreads[id] = nil
    threadOrder.removeAll { $0 == id }
    pendingThreadContextReplacement[id] = nil
  }

  /// Agent Thread.
  public func agentThread(_ id: String) -> AgentThread? {
    guard var thread = agentThreads[id] else { return nil }
    thread.bindings = thread.bindings.map { record in
      var next = record
      next.availability = bindingAvailable(record.binding) ? .available : .unavailable
      return next
    }
    return thread
  }

  /// Newest-first Luồng list, optionally filtered by parent conversation.
  public func agentThreadList(parent: AgentThreadParent? = nil) -> [AgentThreadSummary] {
    threadOrder.reversed().compactMap { id in
      guard let thread = agentThreads[id] else { return nil }
      if let parent, thread.parent != parent { return nil }
      return thread.summary
    }
  }

  /// Threads bound to one item, including unavailable tombstones.
  public func threadsBound(to binding: ThreadBinding) -> [AgentThreadSummary] {
    threadOrder.reversed().compactMap { id in
      guard let thread = agentThreads[id],
        thread.bindings.contains(where: { $0.binding == binding })
      else { return nil }
      return thread.summary
    }
  }

  /// Agent Thread Messages.
  public func agentThreadMessages(id: String) -> [PrototypeMessage] {
    agentThreads[id]?.messages ?? []
  }

  /// Agent Thread Timeline.
  public func agentThreadTimeline(id: String) -> [ConversationTimelineItem] {
    guard let thread = agentThreads[id] else { return [] }
    return ConversationTimeline.merged(messages: thread.messages, components: thread.components)
  }

  /// Main Chat Timeline.
  public func mainChatTimeline() -> [ConversationTimelineItem] {
    ConversationTimeline.merged(messages: messages, components: mainChatComponents)
  }

  /// Automation Timeline.
  public func automationTimeline(id: String) -> [ConversationTimelineItem] {
    guard item(id)?.section == .automations else { return [] }
    let chat = automationChats[id]
    return ConversationTimeline.merged(
      messages: chat?.messages ?? [], components: chat?.components ?? [])
  }

  /// Agent Thread Draft.
  public func agentThreadDraft(id: String) -> String {
    agentThreads[id]?.session.draft ?? ""
  }

  /// Set Agent Thread Draft.
  public func setAgentThreadDraft(_ value: String, id: String) {
    guard var thread = agentThreads[id] else { return }
    thread.session.draft = value
    agentThreads[id] = thread
  }

  /// Agent Thread Session.
  public func agentThreadSession(id: String) -> UnifiedChatSession? {
    agentThreads[id]?.session
  }

  /// Agent Thread Default Context.
  public func agentThreadDefaultContext(id: String) -> ThreadDefaultContext? {
    agentThreads[id]?.defaultContext
  }

  /// Propose Agent Thread Attachment.
  @discardableResult
  public func proposeAgentThreadAttachment(_ context: ChatContext, id: String)
    -> UnifiedChatSession.AttachmentProposal
  {
    guard var thread = agentThreads[id], chatContextAvailable(context) else { return .invalid }
    let result = thread.session.proposeAttachment(context)
    agentThreads[id] = thread
    return result
  }

  /// Resolve Agent Thread Attachment Replacement.
  public func resolveAgentThreadAttachmentReplacement(accept: Bool, id: String) {
    guard var thread = agentThreads[id] else { return }
    thread.session.resolveReplacement(accept: accept)
    if accept, let attachment = thread.session.attachment {
      switch attachment {
      case .work(let workID): thread.defaultContext = .work(workID)
      case .inbox(let inboxID): thread.defaultContext = .inbox(inboxID)
      case .general: break
      }
    }
    agentThreads[id] = thread
  }

  /// Remove Agent Thread Attachment without dropping lookup bindings.
  public func removeAgentThreadAttachment(id: String) {
    guard var thread = agentThreads[id] else { return }
    thread.session.removeAttachment()
    thread.defaultContext = nil
    agentThreads[id] = thread
  }

  /// Agent Thread Attachment Available.
  public func agentThreadAttachmentAvailable(id: String) -> Bool {
    guard let thread = agentThreads[id] else { return false }
    guard let context = thread.session.attachment else { return true }
    return chatContextAvailable(context)
  }

  /// Send a reply in an Agent thread without writing into the parent conversation.
  @discardableResult
  public func sendAgentThread(_ text: String, id: String, at time: Date = Date()) -> Bool {
    guard var thread = agentThreads[id], !thread.status.isTerminal else { return false }
    guard agentThreadAttachmentAvailable(id: id) else {
      feedbackKey = "chat.attachment.unavailable"
      return false
    }
    let priorDraft = thread.session.draft
    thread.session.draft = text
    guard thread.session.send(), let turn = thread.session.turns.last else {
      thread.session.draft = priorDraft
      agentThreads[id] = thread
      return false
    }
    if priorDraft != text { thread.session.draft = priorDraft }
    thread.messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    thread.updatedAt = time
    agentThreads[id] = thread
    return true
  }

  /// Bind.
  @discardableResult
  public func bindAgentThread(
    _ id: String, to binding: ThreadBinding, at time: Date = Date()
  ) -> ThreadBindResult {
    guard var thread = agentThreads[id] else { return .missingThread }
    guard bindingAvailable(binding) else { return .unavailable }
    if thread.bindings.contains(where: { $0.binding == binding }) { return .alreadyBound }
    guard thread.bindings(of: binding.kind).count < AgentThread.bindingLimitPerKind else {
      return .limitReached
    }
    thread.bindings.append(
      .init(binding: binding, availability: .available, boundAt: time))
    if thread.defaultContext == nil {
      seedDefaultContext(&thread, from: binding)
    }
    thread.updatedAt = time
    agentThreads[id] = thread
    return .bound
  }

  /// Unbind.
  @discardableResult
  public func unbindAgentThread(_ id: String, from binding: ThreadBinding) -> Bool {
    guard var thread = agentThreads[id] else { return false }
    let original = thread.bindings.count
    thread.bindings.removeAll { $0.binding == binding }
    guard thread.bindings.count != original else { return false }
    agentThreads[id] = thread
    return true
  }

  /// Remove Agent Thread Default Context.
  public func removeAgentThreadDefaultContext(id: String) {
    guard var thread = agentThreads[id] else { return }
    thread.defaultContext = nil
    thread.session.removeAttachment()
    agentThreads[id] = thread
  }

  /// Replace Agent Thread Default Context.
  @discardableResult
  public func replaceAgentThreadDefaultContext(
    id: String, with context: ThreadDefaultContext
  ) -> UnifiedChatSession.AttachmentProposal {
    guard var thread = agentThreads[id] else { return .invalid }
    guard bindingAvailable(context.binding) else { return .invalid }
    if let chatContext = context.chatContext {
      let result = thread.session.proposeAttachment(chatContext)
      if result == .attached { thread.defaultContext = context }
      agentThreads[id] = thread
      return result
    }
    if thread.defaultContext == context { return .unchanged }
    if thread.defaultContext != nil {
      pendingThreadContextReplacement[id] = context
      agentThreads[id] = thread
      return .replacementRequiresConfirmation
    }
    thread.defaultContext = context
    agentThreads[id] = thread
    return .attached
  }

  /// Resolve Agent Thread Default Context Replacement.
  public func resolveAgentThreadDefaultContextReplacement(id: String, accept: Bool) {
    guard var thread = agentThreads[id] else { return }
    if let pending = pendingThreadContextReplacement[id] {
      if accept { thread.defaultContext = pending }
      pendingThreadContextReplacement[id] = nil
      thread.session.resolveReplacement(accept: accept)
      agentThreads[id] = thread
      return
    }
    thread.session.resolveReplacement(accept: accept)
    if accept, let attachment = thread.session.attachment {
      switch attachment {
      case .work(let workID): thread.defaultContext = .work(workID)
      case .inbox(let inboxID): thread.defaultContext = .inbox(inboxID)
      case .general: break
      }
    }
    agentThreads[id] = thread
  }

  /// Set Agent Thread Status.
  @discardableResult
  public func setAgentThreadStatus(_ status: AgentThreadStatus, id: String, at time: Date = Date())
    -> Bool
  {
    guard var thread = agentThreads[id], !thread.status.isTerminal else { return false }
    thread.status = status
    thread.updatedAt = time
    agentThreads[id] = thread
    return true
  }

  /// Set Agent Thread Todo.
  @discardableResult
  public func setAgentThreadTodo(_ todo: AgentThreadTodo, id: String, at time: Date = Date())
    -> Bool
  {
    guard var thread = agentThreads[id], !thread.status.isTerminal else { return false }
    guard todo.steps.allSatisfy({ !$0.id.isEmpty && !$0.title.isEmpty }),
      Set(todo.steps.map(\.id)).count == todo.steps.count
    else { return false }
    thread.todo = todo
    thread.updatedAt = time
    agentThreads[id] = thread
    return true
  }

  /// Update Agent Thread Step.
  @discardableResult
  public func updateAgentThreadStep(
    threadID: String, stepID: String, status: AgentThreadStep.Status, at time: Date = Date()
  ) -> Bool {
    guard var thread = agentThreads[threadID], !thread.status.isTerminal,
      let index = thread.todo.steps.firstIndex(where: { $0.id == stepID })
    else { return false }
    thread.todo.steps[index].status = status
    thread.updatedAt = time
    agentThreads[threadID] = thread
    return true
  }

  /// Append Agent Thread Component.
  @discardableResult
  public func appendAgentThreadComponent(_ component: ConversationComponent, id: String) -> Bool {
    guard var thread = agentThreads[id] else { return false }
    thread.components.append(component)
    agentThreads[id] = thread
    return true
  }

  /// Append Main Chat Component.
  @discardableResult
  public func appendMainChatComponent(_ component: ConversationComponent) -> Bool {
    mainChatComponents.append(component)
    return true
  }

  /// Complete a thread and deliver only the summary to the parent conversation.
  @discardableResult
  public func completeAgentThread(
    id: String, summary: String, at time: Date = Date()
  ) -> Bool {
    let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
    guard var thread = agentThreads[id], !thread.status.isTerminal, !trimmed.isEmpty else {
      return false
    }
    thread.status = .completed
    thread.completionSummary = trimmed
    thread.updatedAt = time
    agentThreads[id] = thread
    let completion = AgentThreadCompletion(
      threadID: id, parent: thread.parent, summary: trimmed, deliveredAt: time)
    switch thread.parent {
    case .mainChat:
      mainChatThreadCompletions.append(completion)
    case .automation(let automationID):
      automationThreadCompletions[automationID, default: []].append(completion)
    }
    return true
  }

  /// Automation Thread Completions.
  public func automationThreadCompletions(id: String) -> [AgentThreadCompletion] {
    automationThreadCompletions[id] ?? []
  }

  /// Resolve Deep Link.
  public func resolveDeepLink(_ link: DeepLink) -> DeepLinkResolution {
    switch link {
    case .work(let id):
      return item(id) != nil ? .available(link) : .unavailable(link)
    case .inbox(let id):
      return inboxItem(id) != nil ? .available(link) : .unavailable(link)
    case .artifact(let id):
      return document(id) != nil ? .available(link) : .unavailable(link)
    case .source(let id):
      return source(id) != nil ? .available(link) : .unavailable(link)
    case .web(let url):
      guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
        url.host != nil
      else { return .invalid }
      return .available(link)
    }
  }

  func bindingAvailable(_ binding: ThreadBinding) -> Bool {
    switch binding {
    case .work(let id): item(id) != nil
    case .inbox(let id): inboxItem(id) != nil
    case .artifact(let id): document(id) != nil
    }
  }

  func removeThreads(ownedBy parent: AgentThreadParent) {
    let ids = threadOrder.filter { agentThreads[$0]?.parent == parent }
    for id in ids { agentThreads[id] = nil }
    threadOrder.removeAll { ids.contains($0) }
  }

  private func seedDefaultContext(_ thread: inout AgentThread, from binding: ThreadBinding) {
    thread.defaultContext = ThreadDefaultContext(binding)
    if let chatContext = binding.chatContext {
      _ = thread.session.proposeAttachment(chatContext)
    }
  }
}
