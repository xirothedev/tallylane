import SwiftUI
import TallylanePrototype

extension ChatPlaceholderView {
  var parentThreadList: [AgentThreadSummary] {
    if let automationID { return store.agentThreadList(parent: .automation(automationID)) }
    return store.agentThreadList(parent: .mainChat)
  }

  @ViewBuilder var conversationComponents: some View {
    if openThreadID == nil {
      threadChips
      completionSummaries
    } else if let openThreadID, let thread = store.agentThread(openThreadID) {
      threadProgress(thread)
      threadArtifactCards(thread)
    }
    standaloneActions
    if let flow = questionFlow {
      AskQuestionCard(
        flow: flow, automationID: automationID, hasMarkedText: $composerHasMarkedText
      )
      .accessibilityIdentifier("chat.composer.questions")
      .id("chat.composer.questions")
    }
    if let pendingIntakeQuestion,
      case .automationIntakeQuestion(let question) = pendingIntakeQuestion.content
    {
      Text(verbatim: question)
        .font(.headline)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("chat.automation.question")
    }
    if let reviewDraft {
      AutomationReviewQuestion(
        item: reviewDraft,
        onRevision: { request in requestDraftRevision(request, for: reviewDraft.id) },
        onClose: {
          withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            reviewDraftID = nil
            automationError = nil
            retryAutomationInput = nil
            revisingAutomationID = nil
          }
        },
        revisionPending: automationPending,
        revisionError: automationError,
        hasMarkedText: $composerHasMarkedText
      )
      .id(reviewDraft.id)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.composer.draftReview")
      .id("chat.composer.draftReview")
    }
  }

  @ViewBuilder var threadChips: some View {
    let threads = parentThreadList
    if !threads.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(threads) { thread in
          Button {
            openThread(thread.id)
          } label: {
            HStack(spacing: 8) {
              Image(systemName: "bubble.left.and.bubble.right")
                .accessibilityHidden(true)
              Text(thread.title)
                .lineLimit(1)
              Spacer(minLength: 0)
              Text(threadStatusKey(thread.status))
                .font(.caption)
                .foregroundStyle(PrototypeTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
            .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 14))
          }
          .buttonStyle(.plain)
          .disabled(composerHasMarkedText)
          .accessibilityIdentifier("chat.thread.chip.\(thread.id)")
        }
      }
    }
  }

  @ViewBuilder var completionSummaries: some View {
    let completions =
      automationID.map { store.automationThreadCompletions(id: $0) }
      ?? store.mainChatThreadCompletions
    ForEach(completions) { completion in
      VStack(alignment: .leading, spacing: 6) {
        Text("chat.thread.summary")
          .font(.caption.weight(.semibold))
          .foregroundStyle(PrototypeTheme.secondaryText)
        Text(verbatim: completion.summary)
        if let thread = store.agentThread(completion.threadID) {
          boundItemChips(thread)
        }
      }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
      .accessibilityIdentifier("chat.thread.summary.\(completion.threadID)")
    }
  }

  @ViewBuilder var standaloneActions: some View {
    let components =
      openThreadID.map { store.agentThread($0)?.components ?? [] }
      ?? (automationID.map { _ in [ConversationComponent]() } ?? store.mainChatComponents)
    ForEach(components) { component in
      conversationComponentCard(component)
    }
  }

  @ViewBuilder func conversationComponentCard(_ component: ConversationComponent) -> some View {
    switch component {
    case .agentAction(_, let action):
      agentActionCard(action)
        .accessibilityIdentifier("chat.action.\(component.id.uuidString)")
    case .askUserQuestion:
      EmptyView()
    }
  }

  @ViewBuilder func agentActionCard(_ action: AgentAction) -> some View {
    switch action {
    case .progress(let threadID):
      if let thread = store.agentThread(threadID) {
        threadProgress(thread)
      }
    case .suggestion(let title):
      Text(verbatim: title)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
    case .automationDraft(let id):
      if let item = store.item(id) {
        DraftSummary(item: item, showsCitations: true, showsReview: false)
      }
    case .automationIntake(let question):
      Text(verbatim: question)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
    case .context(let binding):
      boundItemChip(binding)
    case .connector(let name, let available):
      Label {
        Text(verbatim: connectorDisplayName(name))
      } icon: {
        Image(systemName: available ? "link" : "link.badge.plus")
      }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
      .accessibilityIdentifier("chat.connector.\(name)")
    case .skill(let title):
      Label {
        Text(verbatim: title)
      } icon: {
        Image(systemName: "sparkles")
      }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
      .accessibilityIdentifier("chat.skill")
    }
  }

  func threadProgress(_ thread: AgentThread) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("chat.thread.progress")
        .font(.caption.weight(.semibold))
        .foregroundStyle(PrototypeTheme.secondaryText)
      ForEach(thread.todo.steps) { step in
        Label {
          Text(verbatim: step.title)
        } icon: {
          Image(systemName: step.status == .completed ? "checkmark.circle.fill" : "circle")
        }
        .font(.subheadline)
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("chat.thread.progress")
  }

  @ViewBuilder func boundItemChips(_ thread: AgentThread) -> some View {
    if !thread.bindings.isEmpty {
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(thread.bindings, id: \.binding) { record in
            boundItemChip(record.binding, available: record.availability == .available)
          }
        }
      }
      .scrollIndicators(.hidden)
    }
  }

  @ViewBuilder func boundItemChip(_ binding: ThreadBinding, available: Bool = true) -> some View {
    let title = boundItemTitle(binding, available: available)
    if available, case .available(let link) = store.resolveDeepLink(deepLink(for: binding)),
      let route = route(for: link)
    {
      Button {
        boundRoute = route
      } label: {
        Text(verbatim: title)
          .font(.caption.weight(.medium))
          .padding(.horizontal, 10)
          .frame(minHeight: 44)
          .background(PrototypeTheme.surface, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("chat.thread.binding.\(binding.itemID)")
    } else {
      Text(verbatim: title)
        .font(.caption.weight(.medium))
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(PrototypeTheme.surface, in: Capsule())
        .accessibilityIdentifier("chat.thread.binding.\(binding.itemID)")
    }
  }

  func boundItemTitle(_ binding: ThreadBinding, available: Bool) -> String {
    guard available else { return locale.appString("chat.attachment.unavailable") }
    switch binding {
    case .work(let id):
      guard let item = store.item(id) else {
        return locale.appString("chat.attachment.unavailable")
      }
      return item.customTitle ?? locale.appString(String.LocalizationValue(item.titleKey))
    case .inbox(let id):
      guard let item = store.inboxItem(id) else {
        return locale.appString("chat.attachment.unavailable")
      }
      return locale.appString(String.LocalizationValue(item.titleKey))
    case .artifact(let id):
      return store.document(id)?.title ?? locale.appString("chat.attachment.unavailable")
    }
  }

  func threadStatusKey(_ status: AgentThreadStatus) -> LocalizedStringKey {
    switch status {
    case .working: "chat.thread.working"
    case .waitingForUser: "chat.thread.waiting"
    case .readyForReview: "chat.thread.ready"
    case .completed: "chat.thread.done"
    case .failed: "chat.thread.failed"
    case .cancelled: "chat.thread.cancelled"
    }
  }

  var welcomeCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("chat.welcome.tools")
        .font(.caption.weight(.semibold))
        .foregroundStyle(PrototypeTheme.secondaryText)
      Text("chat.welcome.tools.detail")
        .font(.headline)
      welcomeStepper
      ForEach(Tip.allCases) { tip in
        Button {
          let prompt = locale.appString(tip.key)
          input.wrappedValue = prompt
          if tip == .recurring { beginAutomation() }
          composerResetToken = UUID()
          composing = true
        } label: {
          Label(locale.appString(tip.key), systemImage: tip.symbol)
            .font(.subheadline.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
            .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("chat.tip.\(tip.id)")
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("chat.welcome")
  }

  var welcomeStepper: some View {
    let acted = !store.messages.isEmpty || store.chatSession.attachment != nil
    let reviewed = store.item("chat-draft") != nil || store.unfinishedQuestionFlow != nil
    return HStack(spacing: 8) {
      welcomeStep(done: true, label: "chat.welcome.step.1")
      welcomeConnector
      welcomeStep(done: acted, label: "chat.welcome.step.2")
      welcomeConnector
      welcomeStep(done: reviewed, label: "chat.welcome.step.3")
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("chat.welcome.tools"))
    .accessibilityIdentifier("chat.welcome.stepper")
  }

  func welcomeStep(done: Bool, label: LocalizedStringKey) -> some View {
    Circle()
      .fill(done ? PrototypeTheme.accent : PrototypeTheme.raised)
      .frame(width: 12, height: 12)
      .accessibilityLabel(Text(label))
  }

  var welcomeConnector: some View {
    Rectangle()
      .fill(PrototypeTheme.separator)
      .frame(height: 2)
  }

  var threadListSheet: some View {
    NavigationStack {
      List {
        if parentThreadList.isEmpty {
          Text("chat.threads.empty")
            .foregroundStyle(PrototypeTheme.secondaryText)
        }
        ForEach(parentThreadList) { thread in
          Button {
            showsThreadList = false
            openThread(thread.id)
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text(thread.title)
              Text(threadStatusKey(thread.status))
                .font(.caption)
                .foregroundStyle(PrototypeTheme.secondaryText)
            }
            .frame(minHeight: 44, alignment: .leading)
          }
          .accessibilityIdentifier("chat.thread.row.\(thread.id)")
        }
      }
      .navigationTitle("chat.threads.list")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close") { showsThreadList = false }
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("chat.threads.sheet")
  }

  func openThread(_ id: String) {
    guard !composerHasMarkedText, store.agentThread(id) != nil else { return }
    saveVisibleDraft()
    if horizontalSizeClass == .regular, !embedded {
      presentedThreadID = id
      return
    }
    openThreadID = id
    editingText = store.agentThreadDraft(id: id)
    composerResetToken = UUID()
  }

  func saveVisibleDraft() {
    if let openThreadID {
      store.setAgentThreadDraft(editingText, id: openThreadID)
    } else if let automationID {
      store.setAutomationDraft(editingText, id: automationID)
    } else {
      store.setDraft(editingText, for: activeContext)
    }
  }

  func closeThread() {
    guard !composerHasMarkedText else { return }
    if let openThreadID {
      store.setAgentThreadDraft(editingText, id: openThreadID)
    }
    if embedded || threadID != nil {
      onClose?()
      return
    }
    openThreadID = nil
    if let automationID {
      editingText = store.automationDraft(id: automationID)
    } else {
      editingText = store.draft(for: activeContext)
    }
    composerResetToken = UUID()
  }
}
