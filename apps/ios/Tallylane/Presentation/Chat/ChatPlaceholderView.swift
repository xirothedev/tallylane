import Accessibility
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

// This is a scripted, session-only Chat preview; no model is called.
struct ChatPlaceholderView: View {
  var context: ChatContext = .general
  var automationID: String?
  var focusOnOpen: Bool = false
  var onClose: (() -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.openMainTriggerInbox) private var openTriggerInbox
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @ScaledMetric(relativeTo: .body) private var composerMinimumHeight: CGFloat = 44
  @State private var activeContext: ChatContext
  @State private var editingText = ""
  @State private var composerResetToken = UUID()
  @State private var composerHasMarkedText = false
  @State private var pendingContextSwitch: ChatContext? = nil
  @State private var pendingClose = false
  @State private var confirmingDelete = false
  @State private var deferredNotice: String? = nil
  @AccessibilityFocusState private var panelFocused: Bool

  init(
    context: ChatContext = .general,
    automationID: String? = nil,
    focusOnOpen: Bool = false,
    onClose: (() -> Void)? = nil
  ) {
    self.context = context
    self.automationID = automationID
    self.focusOnOpen = focusOnOpen
    self.onClose = onClose
    _activeContext = State(initialValue: context)
  }

  private var input: Binding<String> {
    Binding(
      get: { editingText },
      set: {
        editingText = $0
        #if DEBUG
          store.recordDraftEvent(
            "binding.set", context: String(describing: activeContext), value: $0)
        #endif
        if let automationID {
          store.setAutomationDraft($0, id: automationID)
        } else {
          store.setDraft($0, for: activeContext)
        }
      }
    )
  }
  private var messages: [PrototypeMessage] {
    if let automationID { return store.automationMessages(id: automationID) }
    return store.messages(for: activeContext)
  }
  private var hasConversationContent: Bool {
    messages.contains { message in
      if case .greeting = message.content { return false }
      return true
    }
  }
  private var visibleSession: UnifiedChatSession? {
    if let automationID { return store.automationSession(id: automationID) }
    return store.chatSession
  }
  private var attachmentIsReady: Bool {
    guard let visibleSession, visibleSession.pendingReplacement == nil else { return false }
    if let automationID { return store.automationAttachmentAvailable(id: automationID) }
    return store.chatAttachmentAvailable
  }
  @FocusState private var composing: Bool

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 24) {
            Text("demo.notice.body")
              .font(.caption)
              .foregroundStyle(PrototypeTheme.secondaryText)
              .accessibilityFocused($panelFocused)
              .accessibilityIdentifier("chat.prototype.notice")
            if let automationID, let item = store.item(automationID) {
              WorkItemTitle(item: item)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            }
            if automationID == nil, !store.queuedMainTriggers.isEmpty {
              VStack(alignment: .leading, spacing: 8) {
                Text("chat.queue.waiting").font(.caption.weight(.semibold))
                ForEach(store.queuedMainTriggers, id: \.id) { trigger in
                  if let item = store.inboxForMainTrigger(id: trigger.id) {
                    Button {
                      openTriggerInbox(trigger.id)
                    } label: {
                      Text(LocalizedStringKey(item.titleKey))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .disabled(composerHasMarkedText)
                    .accessibilityIdentifier("chat.queue.item.\(trigger.id)")
                  } else if store.mainTriggerHasInbox(id: trigger.id) {
                    Text("chat.attachment.unavailable").foregroundStyle(.secondary)
                  } else {
                    Text("chat.queue.agentOnly").foregroundStyle(.secondary)
                  }
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(14)
              .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
            }
            #if DEBUG && targetEnvironment(simulator)
              if automationID == nil, store.showsDebugMenu {
                Button(
                  "chat.codeSample.run", systemImage: "chevron.left.forwardslash.chevron.right"
                ) {
                  _ = store.runCodeModeSample()
                }
                .disabled(composerHasMarkedText || store.scenario == .failure)
                .accessibilityIdentifier("chat.codeSample.run")
              }
            #endif
            if !hasConversationContent {
              VStack(spacing: 18) {
                Image(systemName: "bubble.left.and.bubble.right")
                  .font(.largeTitle)
                  .foregroundStyle(PrototypeTheme.accent)
                  .accessibilityHidden(true)
                Text(
                  LocalizedStringKey(
                    automationID == nil ? "chat.empty.title" : "chat.automation.empty.title")
                )
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                Text(
                  LocalizedStringKey(
                    automationID == nil ? "chat.empty.message" : "chat.automation.empty.message")
                )
                .foregroundStyle(PrototypeTheme.secondaryText)
                Button(
                  LocalizedStringKey(
                    automationID == nil ? "chat.samplePrompt" : "chat.automation.samplePrompt")
                ) {
                  if let automationID {
                    _ = store.sendAutomation(
                      String(localized: "chat.automation.samplePrompt"), id: automationID)
                  } else {
                    _ = store.send(String(localized: "chat.samplePrompt"))
                  }
                }
                .buttonStyle(.bordered)
                .disabled(composerHasMarkedText || !editingText.isEmpty || !attachmentIsReady)
                .accessibilityIdentifier(
                  automationID == nil ? "chat.samplePrompt" : "chat.automation.samplePrompt")
              }
              .multilineTextAlignment(.center)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 32)
              .accessibilityElement(children: .contain)
              .accessibilityIdentifier("chat.empty")
            }
            ForEach(messages) { message in
              switch message.content {
              case .user(let text):
                VStack(alignment: .trailing, spacing: 6) {
                  Text("chat.you").font(.caption).foregroundStyle(.secondary)
                  if let attachment = message.attachment {
                    attachmentTitle(attachment)
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  }
                  Text(verbatim: text)
                    .padding(14)
                    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .id(message.id)
              case .questionAnswers(let answers):
                VStack(alignment: .leading, spacing: 12) {
                  ForEach(answers.indices, id: \.self) { index in
                    let answer = answers[index]
                    VStack(alignment: .leading, spacing: 4) {
                      Text(verbatim: answer.question).fontWeight(.semibold)
                      Text(verbatim: answer.answers.joined(separator: ", "))
                    }
                  }
                }
                .padding(14)
                .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .id(message.id)
              #if DEBUG && targetEnvironment(simulator)
                case .codeSampleTotal(let component):
                  VStack(alignment: .leading, spacing: 8) {
                    Text("chat.codeSample.label")
                      .font(.caption.weight(.semibold))
                      .foregroundStyle(.secondary)
                      .accessibilityIdentifier("chat.codeSample.label")
                    Text(component.total, format: .number)
                      .font(.title2.weight(.semibold))
                      .accessibilityIdentifier("chat.codeSample.total")
                    HStack {
                      Text("chat.codeSample.sources")
                      Text(component.sourceIDs.count, format: .number)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                  }
                  .padding(16)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                  .overlay(RoundedRectangle(cornerRadius: 16).stroke(PrototypeTheme.separator))
                  .id(message.id)
              #endif
              case .greeting(let greeting):
                VStack(alignment: .leading, spacing: 10) {
                  switch greeting.kind {
                  case .day:
                    Text("chat.greeting.day").accessibilityIdentifier("chat.greeting.message")
                  case .unfinished:
                    Text("chat.greeting.unfinished").accessibilityIdentifier(
                      "chat.greeting.message")
                  case .dayAndUnfinished:
                    Text("chat.greeting.dayAndUnfinished").accessibilityIdentifier(
                      "chat.greeting.message")
                  }
                  if let id = greeting.continuationID, store.canContinueQuestions(id: id) {
                    Button("chat.greeting.continue") { _ = store.continueQuestions(id: id) }
                      .disabled(composerHasMarkedText)
                      .accessibilityIdentifier("chat.greeting.continue")
                  }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(message.id)
              case .sectionRecap(let recap):
                VStack(alignment: .leading, spacing: 6) {
                  Text("chat.section.recap")
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier("chat.section.recap")
                  ForEach(recap.excerpts.indices, id: \.self) { index in
                    Text(verbatim: recap.excerpts[index])
                      .font(.footnote)
                      .accessibilityIdentifier("chat.section.excerpt.\(index)")
                  }
                  if recap.omittedEarlier {
                    Text("chat.section.omitted").font(.caption)
                  }
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(message.id)
              case .automationReply:
                VStack(alignment: .leading, spacing: 14) {
                  Text("chat.scripted")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                  Text("chat.automation.reply")
                    .accessibilityIdentifier("chat.automation.reply")
                  responseActions("chat.automation.reply")
                  Button("chat.questions.demo", systemImage: "questionmark.bubble") {
                    presentSampleQuestions()
                  }
                  .disabled(
                    composerHasMarkedText || store.questions(forAutomation: automationID) != nil
                  )
                  .accessibilityIdentifier("chat.questions.demo")
                }
                .id(message.id)
              case .sampleReply:
                VStack(alignment: .leading, spacing: 14) {
                  Text("chat.scripted")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("chat.prototype.response")
                  Text("chat.sampleReply")
                  responseActions("chat.sampleReply")
                  Button("chat.questions.demo", systemImage: "questionmark.bubble") {
                    presentSampleQuestions()
                  }
                  .disabled(
                    composerHasMarkedText || store.questions(forAutomation: automationID) != nil
                  )
                  .accessibilityIdentifier("chat.questions.demo")
                  if let draft = store.item("chat-draft") {
                    VStack(alignment: .leading, spacing: 20) {
                      WorkItemTitle(item: draft)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                      DraftSummary(item: draft)
                      CitationList(sourceIDs: draft.sourceIDs, contextID: "chat-draft")
                    }
                    .padding(18)
                    .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(PrototypeTheme.separator))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("chat.draft")
                  }
                }
                .id(message.id)
              }
            }
            if store.scenario == .failure {
              VStack(alignment: .leading, spacing: 12) {
                Label("chat.failed", systemImage: "exclamationmark.triangle")
                Button("action.retry") { store.load(.samples) }
                  .accessibilityIdentifier("chat.retry")
              }
            }
            Color.clear.frame(height: 1).id("chat.bottom")
          }
          .padding(20)
          .frame(maxWidth: 660)
          .frame(maxWidth: .infinity)
        }
        .onChange(of: messages.count) { _, _ in
          if let last = messages.last {
            proxy.scrollTo(last.id, anchor: .top)
            if case .sampleReply = last.content {
              AccessibilityNotification.Announcement(
                String(localized: "chat.sampleReply")
              ).post()
            }
          }
        }
        .onChange(of: deferredNotice) { _, newValue in
          guard let newValue else { return }
          AccessibilityNotification.Announcement(newValue).post()
        }
        .onChange(of: store.scenario) { _, newScenario in
          if newScenario == .failure {
            AccessibilityNotification.Announcement(
              String(localized: "chat.failed")
            ).post()
          }
        }
        .background(PrototypeTheme.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
          if automationID == nil { UrgentNoticeBanner() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
          VStack(spacing: 0) {
            if let deferredNotice {
              Text(deferredNotice)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PrototypeTheme.surface)
                .accessibilityIdentifier("chat.composition.deferredNotice")
            }
            if let flow = store.questions(forAutomation: automationID) {
              AskQuestionCard(
                flow: flow, automationID: automationID, hasMarkedText: $composerHasMarkedText)
            } else {
              if let mention = ChatMentionQuery(draft: editingText), !composerHasMarkedText {
                ChatMentionPicker(
                  current: automationID.map { .work($0) } ?? activeContext, search: mention.search
                ) { selected in
                  guard !composerHasMarkedText, proposeAttachment(selected) != .invalid else {
                    return
                  }
                  input.wrappedValue = mention.draftWithoutMention
                  composerResetToken = UUID()
                }
              }
              attachmentControls
              composer
            }
          }
        }
      }
      .navigationTitle(
        LocalizedStringKey(automationID == nil ? "navigation.chat" : "chat.automation.title")
      )
      .navigationBarTitleDisplayMode(.inline)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.content")
      .toolbar {
        if automationID != nil {
          ToolbarItem(placement: .topBarTrailing) {
            Menu {
              Button(role: .destructive) {
                confirmingDelete = true
              } label: {
                Label("automation.delete", systemImage: "trash")
              }
            } label: {
              Label("automation.menu", systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("chat.automation.menu")
          }
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close", systemImage: "xmark") {
            #if DEBUG
              store.recordDraftEvent(
                "close.tap", context: String(describing: activeContext), value: editingText)
            #endif
            if composerHasMarkedText {
              pendingClose = true
              deferredNotice = String(localized: "chat.composition.pendingClose")
            } else {
              if let onClose { onClose() } else { dismiss() }
            }
          }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("chat.close")
        }
      }
      .confirmationDialog(
        "automation.delete.confirm", isPresented: $confirmingDelete, titleVisibility: .visible
      ) {
        Button("automation.delete.action", role: .destructive) {
          guard let automationID, store.deleteAutomation(id: automationID) else { return }
          if let onClose { onClose() } else { dismiss() }
        }
        Button("action.cancel", role: .cancel) {}
      } message: {
        Text("automation.delete.body")
      }
      .interactiveDismissDisabled(composerHasMarkedText || pendingClose)
      .onAppear {
        activeContext = context
        if let automationID {
          editingText = store.automationDraft(id: automationID)
        } else {
          editingText = store.draft(for: activeContext)
          _ = store.visitMainChat()
        }
        if let automationID {
          store.proposeAutomationAttachment(.work(automationID), id: automationID)
        } else if context != .general {
          store.proposeChatAttachment(context)
        }
        if focusOnOpen {
          DispatchQueue.main.async { panelFocused = true }
        }
        #if DEBUG
          store.recordDraftEvent(
            "onAppear", context: String(describing: activeContext), value: editingText)
        #endif
      }
      .onDisappear {
        #if DEBUG
          store.recordDraftEvent(
            "onDisappear", context: String(describing: activeContext), value: editingText)
        #endif
      }
      .onChange(of: context) { _, newContext in
        if composerHasMarkedText {
          pendingContextSwitch = newContext
          deferredNotice = String(localized: "chat.composition.pendingContextSwitch")
        } else {
          applyContextSwitch(to: newContext)
          if focusOnOpen {
            DispatchQueue.main.async { panelFocused = true }
          }
        }
      }
      .onChange(of: composerHasMarkedText) { _, isMarked in
        guard !isMarked else { return }
        if pendingClose {
          pendingClose = false
          deferredNotice = nil
          if let onClose { onClose() } else { dismiss() }
          return
        }
        if let pending = pendingContextSwitch {
          pendingContextSwitch = nil
          deferredNotice = nil
          applyContextSwitch(to: pending)
        } else {
          deferredNotice = nil
        }
        if automationID == nil { _ = store.visitMainChat() }
      }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active, automationID == nil { _ = store.visitMainChat() }
      }
      #if DEBUG
        .overlay(alignment: .bottomLeading) {
          if store.showsDraftTimelineDebug {
            Text(
              store.draftTimeline.map {
                "\($0.order):\($0.name)[\($0.context)]len=\($0.valueLength):\($0.value)"
              }.joined(separator: "\n")
            )
            .font(.system(size: 8))
            .opacity(0.01)
            .accessibilityIdentifier("debug.draftTimeline")
            .accessibilityLabel(
              Text(
                store.draftTimeline.map {
                  "\($0.order):\($0.name)[\($0.context)]len=\($0.valueLength):\($0.value)"
                }.joined(separator: "|")))
          }
        }
      #endif
    }
  }

  private var canSend: Bool {
    !composerHasMarkedText && attachmentIsReady
      && !input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private var composer: some View {
    HStack(alignment: .bottom, spacing: 12) {
      #if canImport(UIKit)
        ChatComposerTextView(
          text: input,
          prompt: String(localized: "chat.prompt"),
          isFocused: $composing,
          onSubmit: send,
          resetToken: composerResetToken,
          hasMarkedText: Binding(
            get: { composerHasMarkedText },
            set: {
              composerHasMarkedText = $0
              store.setChatCompositionActive($0)
            }
          )
        )
        .frame(minHeight: composerMinimumHeight, maxHeight: max(96, composerMinimumHeight))
      #else
        TextField("chat.prompt", text: input, axis: .vertical)
          .lineLimit(1...4)
          .focused($composing)
          .submitLabel(.send)
          .onSubmit(send)
          .accessibilityLabel(Text("chat.prompt"))
          .accessibilityIdentifier("chat.composer")
      #endif
      Button("chat.send", systemImage: "arrow.up") { send() }
        .labelStyle(.iconOnly)
        .font(.body.weight(.semibold))
        .frame(width: 44, height: 44)
        .background(
          canSend ? AnyShapeStyle(PrototypeTheme.accent) : AnyShapeStyle(PrototypeTheme.raised),
          in: Circle()
        )
        .foregroundStyle(canSend ? Color.white : PrototypeTheme.secondaryText)
        .contentShape(Circle())
        .disabled(!canSend)
        .accessibilityIdentifier("chat.send")
    }
    .padding(.leading, 14)
    .padding(.trailing, 8)
    .padding(.vertical, 8)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
  }

  @ViewBuilder private func responseActions(_ key: String.LocalizationValue) -> some View {
    HStack(spacing: 16) {
      Button("chat.copy", systemImage: "doc.on.doc") {
        #if canImport(UIKit)
          UIPasteboard.general.string = String(localized: key)
        #endif
      }
      .labelStyle(.iconOnly)
      .frame(minWidth: 44, minHeight: 44)
      .accessibilityIdentifier("chat.copy")
    }
    Text("chat.disclaimer")
      .font(.caption)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("chat.disclaimer")
  }

  @ViewBuilder private var attachmentControls: some View {
    if let session = visibleSession, let attachment = session.attachment {
      VStack(alignment: .leading, spacing: 8) {
        Label("chat.attachment.label", systemImage: "paperclip")
          .font(.caption.weight(.semibold))
          .accessibilityIdentifier("chat.attachment")
        attachmentTitle(attachment)
        Button("chat.attachment.remove", systemImage: "xmark.circle") {
          if let automationID {
            store.removeAutomationAttachment(id: automationID)
          } else {
            store.removeChatAttachment()
          }
        }
        .frame(minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .disabled(composerHasMarkedText)
        .accessibilityIdentifier("chat.attachment.remove")
        if let replacement = session.pendingReplacement {
          Text("chat.attachment.replacePrompt").font(.caption)
          attachmentTitle(replacement)
          ViewThatFits(in: .horizontal) {
            HStack { replacementActions }
            VStack(alignment: .leading) { replacementActions }
          }
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.surface)
    }
  }

  @ViewBuilder private var replacementActions: some View {
    Button("chat.attachment.replace") { resolveAttachment(accept: true) }
      .disabled(composerHasMarkedText)
      .accessibilityIdentifier("chat.attachment.replace")
    Button("chat.attachment.keep") { resolveAttachment(accept: false) }
      .disabled(composerHasMarkedText)
      .accessibilityIdentifier("chat.attachment.keep")
  }

  @ViewBuilder private func attachmentTitle(_ context: ChatContext) -> some View {
    switch context {
    case .work(let id):
      if let item = store.item(id) {
        WorkItemTitle(item: item)
      } else {
        Text("chat.attachment.unavailable")
      }
    case .inbox(let id):
      if let item = store.inboxItem(id) {
        Text(LocalizedStringKey(item.titleKey))
      } else {
        Text("chat.attachment.unavailable")
      }
    case .general:
      Text("chat.attachment.unavailable")
    }
  }

  private func applyContextSwitch(to newContext: ChatContext) {
    pendingContextSwitch = nil
    activeContext = newContext
    if newContext != .general { store.proposeChatAttachment(newContext) }
  }

  private func proposeAttachment(_ context: ChatContext) -> UnifiedChatSession.AttachmentProposal {
    if let automationID { return store.proposeAutomationAttachment(context, id: automationID) }
    return store.proposeChatAttachment(context)
  }

  private func resolveAttachment(accept: Bool) {
    if let automationID {
      store.resolveAutomationAttachment(accept: accept, id: automationID)
    } else {
      store.resolveChatAttachmentReplacement(accept: accept)
    }
  }

  private func send() {
    guard !composerHasMarkedText else { return }
    let sent: Bool
    if let automationID {
      sent = store.sendAutomation(input.wrappedValue, id: automationID)
    } else {
      sent = store.send(input.wrappedValue)
    }
    if sent {
      input.wrappedValue = ""
      composing = false
      composerResetToken = UUID()
    }
  }

  private func presentSampleQuestions() {
    let frequencyPrompt =
      automationID == nil
      ? String(localized: "chat.questions.prompt.frequency")
      : String(localized: "chat.questions.prompt.automation")
    guard !composerHasMarkedText,
      let frequency = ChatQuestion(
        id: "frequency", prompt: frequencyPrompt,
        mode: .single,
        options: [
          .init(
            id: "weekly", label: String(localized: "chat.questions.frequency.weekly"),
            note: String(localized: "chat.questions.frequency.weekly.note")),
          .init(
            id: "monthly", label: String(localized: "chat.questions.frequency.monthly"),
            note: String(localized: "chat.questions.frequency.monthly.note")),
        ]),
      let detail = ChatQuestion(
        id: "detail", prompt: String(localized: "chat.questions.prompt.detail"),
        mode: .multiple,
        options: [
          .init(
            id: "amount", label: String(localized: "chat.questions.detail.amount"),
            note: String(localized: "chat.questions.detail.amount.note")),
          .init(
            id: "sources", label: String(localized: "chat.questions.detail.sources"),
            note: String(localized: "chat.questions.detail.sources.note")),
        ])
    else { return }
    _ = store.startQuestions([frequency, detail], automationID: automationID)
  }
}

#if canImport(UIKit)
  import UIKit

  /// UIKit-backed multiline composer to avoid SwiftUI TextField(axis:.vertical) binding lag
  /// on quick dismiss (close button or interactive sheet dismissal). Commits on each unmarked
  /// text change and on end editing; does not commit/replace while marked text is active.
  struct ChatComposerTextView: UIViewRepresentable {
    @Binding var text: String
    var prompt: String
    var isFocused: FocusState<Bool>.Binding
    var onSubmit: () -> Void
    var resetToken: UUID = UUID()
    var hasMarkedText: Binding<Bool> = .constant(false)
    var identifier: String = "chat.composer"

    private static let placeholderTag = 999

    static func shouldBlockSendOrReset(hasMarkedText: Bool) -> Bool { hasMarkedText }
    static func shouldApplyExternalReset(
      isFirstResponder: Bool, tokenChanged: Bool, hasMarkedText: Bool
    ) -> Bool {
      (!isFirstResponder || tokenChanged) && !hasMarkedText
    }

    static func syncComposition(
      from view: UITextView, text: Binding<String>, hasMarkedText: Binding<Bool>
    ) {
      guard view.markedTextRange == nil else {
        if !hasMarkedText.wrappedValue { hasMarkedText.wrappedValue = true }
        return
      }
      let value = view.text ?? ""
      if text.wrappedValue != value { text.wrappedValue = value }
      // Commit the final text before a pending close or context change can run.
      if hasMarkedText.wrappedValue { hasMarkedText.wrappedValue = false }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
      context.coordinator.lastResetToken = resetToken
      let view = UITextView()
      view.delegate = context.coordinator
      view.font = UIFont.preferredFont(forTextStyle: .body)
      view.adjustsFontForContentSizeCategory = true
      view.backgroundColor = .clear
      view.isScrollEnabled = true
      view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
      view.textContainer.lineFragmentPadding = 0
      view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      view.accessibilityIdentifier = identifier
      view.accessibilityLabel = prompt
      view.returnKeyType = .send

      let placeholder = UILabel()
      placeholder.text = prompt
      placeholder.font = UIFont.preferredFont(forTextStyle: .body)
      placeholder.adjustsFontForContentSizeCategory = true
      placeholder.textColor = .placeholderText
      placeholder.numberOfLines = 1
      placeholder.lineBreakMode = .byTruncatingTail
      placeholder.translatesAutoresizingMaskIntoConstraints = false
      placeholder.isAccessibilityElement = false
      placeholder.tag = Self.placeholderTag
      view.addSubview(placeholder)
      NSLayoutConstraint.activate([
        placeholder.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
        placeholder.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -4),
        placeholder.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
      ])
      placeholder.isHidden = !text.isEmpty
      if !text.isEmpty { view.text = text }
      return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
      context.coordinator.parent = self
      let tokenChanged = context.coordinator.lastResetToken != resetToken
      let markedActive = view.markedTextRange != nil
      if tokenChanged && !markedActive {
        context.coordinator.lastResetToken = resetToken
      }
      if context.coordinator.parent.hasMarkedText.wrappedValue != markedActive {
        DispatchQueue.main.async { [weak view] in
          guard let view else { return }
          context.coordinator.parent.hasMarkedText.wrappedValue = view.markedTextRange != nil
        }
      }

      // Apply binding->view only for explicit programmatic resets (send/context switch)
      // or when not first responder. Do NOT push during normal focused typing: SwiftUI may
      // deliver stale binding updates that would overwrite active input.
      let shouldApplyExternal = Self.shouldApplyExternalReset(
        isFirstResponder: view.isFirstResponder, tokenChanged: tokenChanged,
        hasMarkedText: markedActive)
      if shouldApplyExternal, !markedActive, view.text != text {
        view.text = text
        if let placeholder = view.viewWithTag(Self.placeholderTag) as? UILabel {
          placeholder.isHidden = !((view.text ?? "").isEmpty)
        }
      }

      if let placeholder = view.viewWithTag(Self.placeholderTag) as? UILabel {
        placeholder.text = prompt
        placeholder.isHidden = !((view.text ?? "").isEmpty)
      }
      view.accessibilityLabel = prompt
      if isFocused.wrappedValue && !view.isFirstResponder {
        view.becomeFirstResponder()
      }
      // Resign only for explicit programmatic unfocus (e.g. send sets composing=false + resetToken).
      // Avoid resigning on incidental SwiftUI updates to prevent focus/input races.
      let expectedToken = resetToken
      if !isFocused.wrappedValue && view.isFirstResponder && tokenChanged && !markedActive {
        DispatchQueue.main.async {
          guard context.coordinator.lastResetToken == expectedToken else { return }
          guard !context.coordinator.parent.isFocused.wrappedValue else { return }
          guard view.isFirstResponder else { return }
          guard view.markedTextRange == nil else { return }
          view.resignFirstResponder()
        }
      }
    }

    static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
      // Defensive commit on teardown (interactive dismiss / sheet removal).
      let value = uiView.text ?? ""
      guard uiView.markedTextRange == nil else { return }
      if coordinator.parent.text != value {
        coordinator.parent.text = value
      }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
      var parent: ChatComposerTextView
      var lastResetToken: UUID
      init(_ parent: ChatComposerTextView) {
        self.parent = parent
        self.lastResetToken = parent.resetToken
      }

      func textViewDidChange(_ textView: UITextView) {
        let value = textView.text ?? ""
        if let placeholder = textView.viewWithTag(ChatComposerTextView.placeholderTag) as? UILabel {
          placeholder.isHidden = !value.isEmpty
        }
        ChatComposerTextView.syncComposition(
          from: textView, text: parent.$text, hasMarkedText: parent.hasMarkedText)
      }

      func textViewDidEndEditing(_ textView: UITextView) {
        ChatComposerTextView.syncComposition(
          from: textView, text: parent.$text, hasMarkedText: parent.hasMarkedText)
        guard textView.markedTextRange == nil else { return }
        if parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = false }
      }

      func textViewDidBeginEditing(_ textView: UITextView) {
        if !parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = true }
      }

      func textView(
        _ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String
      ) -> Bool {
        if text == "\n" {
          // Submit only when there is no active marked composition.
          guard
            !ChatComposerTextView.shouldBlockSendOrReset(
              hasMarkedText: textView.markedTextRange != nil)
          else { return true }
          parent.onSubmit()
          return false
        }
        return true
      }
    }
  }
#endif
