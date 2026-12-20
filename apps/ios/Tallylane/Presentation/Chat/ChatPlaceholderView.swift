import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

// General demo replies are scripted. Automation intake uses the on-device model when available.
struct ChatPlaceholderView: View {
  var context: ChatContext = .general
  var automationID: String?
  var focusOnOpen: Bool = false
  var startAutomation = false
  var onClose: (() -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(LocalDiagnostics.self) private var diagnostics
  @Environment(\.openMainTriggerInbox) private var openTriggerInbox
  @Environment(\.saveAgentImageDraft) private var saveImageDraft
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.locale) private var locale
  @State private var activeContext: ChatContext
  @State private var editingText = ""
  @State private var composerResetToken = UUID()
  @State private var composerHasMarkedText = false
  @State private var pendingContextSwitch: ChatContext? = nil
  @State private var pendingClose = false
  @State private var confirmingDelete = false
  @State private var deferredNotice: String? = nil
  @State private var showsAttachmentPicker = false
  @State private var composerExpanded = false
  @State private var composerEditorWidth: CGFloat = 0
  @State private var reviewDraftID: String?
  @State private var copiedMessage: UUID?
  @State private var selectingPhoto = false
  @State private var selectedPhoto: PhotosPickerItem?
  @State private var photo: CGImage?
  @State private var scanID: UUID?
  @State private var photoReview: AgentPhotoReview.Details?
  @State private var photoFailure = false
  @State private var retainedPreview = false
  @State private var savedImageDraft = false
  @State private var photoSaveFailed = false
  @State private var automationAnswers: [String] = []
  @State private var automationMode = false
  @State private var automationRequest: String?
  @State private var revisingAutomationID: String?
  @State private var automationStage: LocalizedStringKey?
  @State private var retryAutomationInput: String?
  @State private var manualAutomation: ManualAutomation?
  @State private var cloudAutomation: CloudAutomationSheet?
  @State private var cloudAutomationMode = false
  @AppStorage("automation.localModel") private var localModel = "apple"
  @AppStorage("agent.preferredTip") private var preferredTip = ""
  private var automationPending: Bool { automationRequest != nil }
  private var localAutomationAvailable: Bool {
    localModel == "apple" && AutomationIntake.isAvailable(in: locale)
  }
  @State private var automationError: LocalizedStringKey?
  @AccessibilityFocusState private var panelFocused: Bool

  init(
    context: ChatContext = .general,
    automationID: String? = nil,
    focusOnOpen: Bool = false,
    startAutomation: Bool = false,
    onClose: (() -> Void)? = nil
  ) {
    self.context = context
    self.automationID = automationID
    self.focusOnOpen = focusOnOpen
    self.startAutomation = startAutomation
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
  private var reviewDraft: PrototypeWorkItem? {
    guard !automationMode, let reviewDraftID,
      let draft = store.item(reviewDraftID), [.draft, .awaitingApproval].contains(draft.status)
    else { return nil }
    return draft
  }
  private var questionFlow: AskQuestionFlow? { store.questions(forAutomation: automationID) }
  private var activeMention: ChatMentionQuery? {
    guard !composerHasMarkedText, reviewDraft == nil else { return nil }
    return ChatMentionQuery(draft: editingText)
  }

  private var hasComposerExtension: Bool {
    questionFlow != nil || (!composerHasMarkedText && showsAttachmentPicker)
      || activeMention != nil || pendingIntakeQuestion != nil || reviewDraft != nil
  }

  private var composerPrompt: String.LocalizationValue {
    if pendingIntakeQuestion != nil { return "automation.intake.answer" }
    if automationMode { return "automation.composer.prompt" }
    return "chat.prompt"
  }
  private var pendingIntakeQuestion: PrototypeMessage? {
    guard automationMode, !automationPending, let last = messages.last,
      case .automationIntakeQuestion = last.content
    else { return nil }
    return last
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
  @State private var nativeComposerFocused = false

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
                PrototypeGlyph(symbol: AppDestination.chat.symbol)
                  .frame(width: 34, height: 34)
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
                if let automationID {
                  Button("chat.automation.samplePrompt") {
                    _ = store.sendAutomation(
                      locale.appString("chat.automation.samplePrompt"), id: automationID)
                  }
                  .buttonStyle(.bordered)
                  .disabled(composerHasMarkedText || !editingText.isEmpty || !attachmentIsReady)
                  .accessibilityIdentifier("chat.automation.samplePrompt")
                } else {
                  Button("chat.sample.try") {
                    _ = store.send(locale.appString("chat.samplePrompt"))
                  }
                  .font(.footnote)
                  .disabled(composerHasMarkedText || !editingText.isEmpty || !attachmentIsReady)
                  .accessibilityIdentifier("chat.samplePrompt")
                }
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
                  responseActions("chat.automation.reply", id: message.id)
                  Button("chat.questions.demo", systemImage: "questionmark.bubble") {
                    presentSampleQuestions()
                  }
                  .disabled(
                    composerHasMarkedText || store.questions(forAutomation: automationID) != nil
                  )
                  .accessibilityIdentifier("chat.questions.demo")
                }
                .id(message.id)
              case .automationIntakeQuestion(let question):
                if pendingIntakeQuestion?.id != message.id {
                  Text(verbatim: question)
                    .accessibilityIdentifier("chat.automation.question")
                    .id(message.id)
                }
              case .automationDraft(let id):
                if let draft = store.item(id), isLatestDraftMessage(message, draftID: id) {
                  VStack(alignment: .leading, spacing: 16) {
                    if draft.status == .draft || draft.status == .awaitingApproval {
                      Label("automation.review.ready", systemImage: "checkmark.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    }
                    WorkItemTitle(item: draft).font(.headline)
                    DraftSummary(item: draft, showsCitations: true, showsReview: false)
                    reviewDraftButton(draft)
                  }
                  .accessibilityElement(children: .contain)
                  .accessibilityIdentifier("chat.automation.proposal")
                  .id(message.id)
                }
              case .sampleReply:
                VStack(alignment: .leading, spacing: 14) {
                  Text("chat.scripted")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("chat.prototype.response")
                  MarkdownProse(locale.appString("chat.sampleReply"))
                  responseActions("chat.sampleReply", id: message.id)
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
                      DraftSummary(item: draft, showsCitations: true, showsReview: false)
                      reviewDraftButton(draft)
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
            if let automationStage {
              HStack(spacing: 10) {
                ProgressView().accessibilityHidden(true)
                Text(automationStage).contentTransition(.opacity)
              }
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .accessibilityIdentifier("chat.automation.progress")
            }
            if let retryAutomationInput, !automationPending {
              Button("action.retry") {
                startAutomationRequest(
                  retryAutomationInput, showMessage: false, revisionID: revisingAutomationID)
              }
              .accessibilityIdentifier("chat.automation.retry")
            }
            Color.clear.frame(height: 1).id("chat.bottom")
          }
          .padding(20)
          .frame(maxWidth: 660)
          .frame(maxWidth: .infinity)
        }
        .onChange(of: automationPending) { _, pending in
          if pending { proxy.scrollTo("chat.bottom", anchor: .bottom) }
        }
        .onChange(of: messages.count) { _, _ in
          if !automationPending, let last = messages.last {
            proxy.scrollTo(last.id, anchor: .top)
            if case .sampleReply = last.content {
              if !messages.dropLast().contains(where: {
                if case .sampleReply = $0.content { return true }
                return false
              }), let draft = store.item("chat-draft") {
                presentDraftReview(draft.id)
              }
              AccessibilityNotification.Announcement(
                MarkdownProse.plainText(locale.appString("chat.sampleReply"))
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
              locale.appString("chat.failed")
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
            if automationID == nil, store.scenario != .failure, !automationMode,
              editingText.isEmpty, photo == nil, !hasComposerExtension
            {
              agentTips
            }
            composer
          }
          .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: questionFlow != nil)
          .background(PrototypeTheme.canvas)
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
              Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .accessibilityLabel(Text("automation.menu"))
            }
            .accessibilityIdentifier("chat.automation.menu")
          }
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close", systemImage: "xmark", action: close)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("chat.close")
        }
      }
      .accessibilityAction(.escape, close)
      .photosPicker(isPresented: $selectingPhoto, selection: $selectedPhoto, matching: .images)
      .task(id: selectedPhoto) { await loadPhoto() }
      .task(id: scanID) { await readPhoto() }
      .alert("transaction.storage.error", isPresented: $photoSaveFailed) {
        Button("action.done", role: .cancel) {}
      }
      .task(id: automationRequest) {
        if let automationRequest { await reviewAutomation(automationRequest) }
      }
      .sheet(item: $manualAutomation) { draft in
        AutomationTextEditor(title: draft.title, instructions: draft.instructions) {
          saveManualAutomation(draft, title: $0, instructions: $1)
        }
      }
      .sheet(item: $cloudAutomation) { sheet in
        AutomationCloudIntakeSheet(
          input: sheet.input,
          revisionID: sheet.revisionID,
          onQuestion: { acceptCloudQuestion($0, instruction: sheet.instruction) },
          onDraft: {
            acceptCloudDraft($0, instructions: $1, revisionID: $2, instruction: sheet.instruction)
          }
        )
      }
      .confirmationDialog(
        "automation.delete.confirm", isPresented: $confirmingDelete, titleVisibility: .visible
      ) {
        Button("automation.delete.action", role: .destructive) {
          guard let automationID, store.deleteAutomation(id: automationID) else {
            PrototypeHaptics.error()
            return
          }
          PrototypeHaptics.warning()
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
          if startAutomation { beginAutomation() }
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
          deferredNotice = locale.appString("chat.composition.pendingContextSwitch")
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
      .onChange(of: questionFlow != nil) { _, isAsking in
        if isAsking {
          composing = false
          composerResetToken = UUID()
          showsAttachmentPicker = false
        }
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
    questionFlow == nil && reviewDraft == nil && !composerHasMarkedText && !automationPending
      && attachmentIsReady
      && !input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  @ViewBuilder private var composerExtension: some View {
    if let flow = questionFlow {
      AskQuestionCard(
        flow: flow, automationID: automationID, hasMarkedText: $composerHasMarkedText
      )
      .transition(.opacity)
    } else if let mention = activeMention {
      ChatMentionPicker(
        current: automationID.map { .work($0) } ?? activeContext, search: mention.search
      ) { selected in
        guard !composerHasMarkedText, proposeAttachment(selected) != .invalid else { return }
        input.wrappedValue = mention.draftWithoutMention
        showsAttachmentPicker = false
        composerResetToken = UUID()
      }
    } else if showsAttachmentPicker, !composerHasMarkedText {
      ChatMentionPicker(
        current: automationID.map { .work($0) } ?? activeContext, search: ""
      ) { selected in
        guard !composerHasMarkedText, proposeAttachment(selected) != .invalid else { return }
        showsAttachmentPicker = false
      }
    } else if let pendingIntakeQuestion,
      case .automationIntakeQuestion(let question) =
        pendingIntakeQuestion.content
    {
      Text(verbatim: question)
        .font(.headline)
        .padding(.vertical, 8)
        .modifier(ChatComposerExtensionContent())
        .accessibilityIdentifier("chat.automation.question")
    } else if let reviewDraft {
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
      .modifier(ChatComposerExtensionContent())
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.composer.draftReview")
    }
  }

  @ViewBuilder private func reviewDraftButton(_ draft: PrototypeWorkItem) -> some View {
    if [.draft, .awaitingApproval].contains(draft.status) {
      Button("automation.review.open", systemImage: "questionmark.bubble") {
        presentDraftReview(draft.id)
      }
      .font(.subheadline.weight(.medium))
      .disabled(composerHasMarkedText || automationMode || automationPending || questionFlow != nil)
      .accessibilityIdentifier("draft.review.open.\(draft.id)")
    }
  }

  private func presentDraftReview(_ id: String) {
    guard !composerHasMarkedText else { return }
    composing = false
    composerResetToken = UUID()
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
      showsAttachmentPicker = false
      if reviewDraftID != id {
        automationError = nil
        retryAutomationInput = nil
        revisingAutomationID = nil
      }
      reviewDraftID = id
    }
  }

  private enum Tip: String, CaseIterable, Identifiable {
    case recurring, spending, uncategorized
    var id: String { rawValue }

    var key: String.LocalizationValue {
      switch self {
      case .recurring: "chat.samplePrompt"
      case .spending: "chat.tip.spending"
      case .uncategorized: "chat.tip.uncategorized"
      }
    }

    var symbol: String {
      switch self {
      case .recurring: "repeat"
      case .spending: "chart.bar.xaxis"
      case .uncategorized: "tag"
      }
    }

    func matches(_ prompt: String) -> Bool {
      let terms: [String]
      switch self {
      case .recurring: terms = ["automation", "recurring", "tu dong hoa", "dinh ky", "moi tuan"]
      case .spending: terms = ["spending", "how much", "chi tieu", "chi bao nhieu"]
      case .uncategorized:
        terms = ["uncategorized", "missing a category", "thieu danh muc", "chua co danh muc"]
      }
      return terms.contains(where: { prompt.contains($0) })
    }
  }

  private var agentTips: some View {
    let recentPrompts = messages.suffix(32).compactMap { message -> String? in
      guard case .user(let prompt) = message.content else { return nil }
      return prompt.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        .replacingOccurrences(of: "đ", with: "d")
    }
    let scores = Tip.allCases.map { tip in
      let score = tip.rawValue == preferredTip ? 33 : recentPrompts.filter(tip.matches).count
      return (tip: tip, score: score)
    }
    let tips = scores.sorted { $0.score > $1.score }.map(\.tip)
    return ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(tips) { tip in
          Button {
            let prompt = locale.appString(tip.key)
            input.wrappedValue = prompt
            if tip == .recurring { beginAutomation() }
            composerResetToken = UUID()
            composing = true
          } label: {
            Label(locale.appString(tip.key), systemImage: tip.symbol)
              .font(.footnote.weight(.medium))
              .lineLimit(1)
              .padding(.horizontal, 12)
              .frame(minHeight: 44)
              .background(PrototypeTheme.raised, in: Capsule())
              .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .contextMenu {
            if preferredTip == tip.rawValue {
              Button("chat.tip.forget", systemImage: "pin.slash") {
                preferredTip = ""
                PrototypeHaptics.selection()
              }
            } else {
              Button("chat.tip.remember", systemImage: "pin") {
                preferredTip = tip.rawValue
                PrototypeHaptics.selection()
              }
            }
          }
          .accessibilityIdentifier("chat.tip.\(tip.id)")
        }
      }
      .padding(.horizontal, 16)
    }
    .scrollIndicators(.hidden)
    .padding(.bottom, 4)
    .disabled(composerHasMarkedText || !attachmentIsReady)
  }

  private var composer: some View {
    let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    return VStack(spacing: 0) {
      composerExtension
      if questionFlow == nil, reviewDraft == nil {
        if hasComposerExtension {
          Divider().padding(.horizontal, 12)
        }
        composerInput
      }
    }
    .padding(4)
    .modifier(GlassControlSurface(shape: shape, interactive: false))
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
    .frame(maxWidth: 660)
    .frame(maxWidth: .infinity)
  }

  private func toggleContextPicker() {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
      showsAttachmentPicker.toggle()
    }
  }

  private var showsKeyboardTools: Bool {
    #if canImport(UIKit)
      let focused = nativeComposerFocused
    #else
      let focused = composing
    #endif
    return focused && !showsAttachmentPicker && !automationPending
  }

  private var attachmentMenu: some View {
    Menu {
      Button("chat.attachment.addContext", systemImage: "link", action: toggleContextPicker)
        .accessibilityIdentifier("chat.attachment.context")
      Button(photo == nil ? "chat.photo.add" : "chat.photo.replace", systemImage: "photo") {
        selectingPhoto = true
      }
      .accessibilityIdentifier("chat.attachment.photo")
    } label: {
      Image(systemName: "paperclip")
        .font(.system(size: 16, weight: .semibold))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(PrototypeTheme.secondaryText)
    .disabled(composerHasMarkedText)
    .accessibilityLabel(Text("chat.attachment.menu"))
    .accessibilityIdentifier("chat.attachment.add")
  }

  private var composerInput: some View {
    VStack(spacing: 0) {
      if let automationError {
        Text(automationError).font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .padding(10)
          .accessibilityIdentifier("chat.automation.error")
      }
      attachmentControls
      photoControls
      composerEditor
        .padding(.trailing, automationMode && !automationPending ? 0 : 4)
    }
  }

  private var composerEditor: some View {
    let stacked = composerExpanded || (automationMode && !automationPending)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .bottom, spacing: 2) {
        if !stacked { attachmentMenu }
        composerTextField
        if !stacked { composerTrailingControls }
      }
      if stacked {
        HStack(spacing: 2) {
          attachmentMenu
          Spacer(minLength: 0)
          composerTrailingControls
        }
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: stacked)
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: { width in
      if width > 0 { composerEditorWidth = width }
    }
  }

  /// Width the text has while attachment and keyboard controls share the first row.
  /// Wrapping is always measured against this width so a short draft does not stay
  /// expanded only because the field became wider.
  private var compactComposerTextWidth: CGFloat {
    var reserved: CGFloat = 44
    if showsKeyboardTools { reserved += 44 }
    if automationMode && !automationPending {
      reserved += 44
      if CloudAutomationConfiguration.isAvailable { reserved += 44 }
    }
    guard composerEditorWidth > reserved + 48 else { return 0 }
    return composerEditorWidth - reserved - 8
  }

  private var composerTextField: some View {
    Group {
      #if canImport(UIKit)
        ChatComposerTextView(
          text: input,
          prompt: locale.appString(composerPrompt),
          isFocused: $composing,
          onSubmit: send,
          resetToken: composerResetToken,
          hasMarkedText: Binding(
            get: { composerHasMarkedText },
            set: {
              composerHasMarkedText = $0
              store.setChatCompositionActive($0)
            }
          ),
          onFocusChange: { nativeComposerFocused = $0 },
          measureWidth: compactComposerTextWidth,
          onLineCountChange: updateComposerExpansion
        )
        .frame(minHeight: 44)
      #else
        TextField(locale.appString(composerPrompt), text: input, axis: .vertical)
          .lineLimit(1...4)
          .focused($composing)
          .submitLabel(.send)
          .onSubmit(send)
          .accessibilityIdentifier("chat.composer")
      #endif
    }
  }

  @ViewBuilder private var composerTrailingControls: some View {
    if showsKeyboardTools {
      Button("composer.keyboard.hide", systemImage: "keyboard.chevron.compact.down") {
        composing = false
        composerResetToken = UUID()
      }
      .labelStyle(.iconOnly)
      .buttonStyle(ComposerToolButtonStyle())
      .accessibilityIdentifier("chat.keyboard.dismiss")
      .disabled(composerHasMarkedText)
    }
    if automationMode && !automationPending && CloudAutomationConfiguration.isAvailable {
      Button {
        let instruction = editingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if instruction.isEmpty {
          automationError = "automation.prompt"
        } else {
          presentCloudDraft(instruction)
        }
      } label: {
        Label("automation.cloud.use", systemImage: "cloud")
          .labelStyle(.iconOnly)
          .font(.system(size: 14, weight: .semibold))
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .disabled(composerHasMarkedText)
      .accessibilityIdentifier("chat.automation.cloud")
    }
    if automationMode && !automationPending {
      Button {
        cancelAutomationIntake()
      } label: {
        Label("automation.cancelIntake", systemImage: "xmark")
          .labelStyle(.iconOnly)
          .font(.system(size: 14, weight: .semibold))
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .disabled(composerHasMarkedText)
      .accessibilityIdentifier("chat.automation.cancel")
    }
  }

  private func updateComposerExpansion(_ lines: Int) {
    let multiline = input.wrappedValue.contains("\n") || lines > 1
    if composerExpanded != multiline { composerExpanded = multiline }
  }

  @ViewBuilder private var photoControls: some View {
    if let photo {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 10) {
          Image(decorative: photo, scale: 1)
            .resizable()
            .scaledToFill()
            .frame(width: 40, height: 40)
            .clipShape(.rect(cornerRadius: 7))
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 3) {
            Text("chat.photo.preview").font(.subheadline.weight(.medium))
            Text("chat.photo.local").font(.caption).foregroundStyle(PrototypeTheme.secondaryText)
          }
          .accessibilityIdentifier("chat.photo.preview")
          Spacer(minLength: 0)
          Button(action: clearPhoto) { responseIcon("xmark") }
            .accessibilityLabel(Text("chat.attachment.remove"))
            .accessibilityIdentifier("chat.photo.remove")
        }
        if scanID != nil {
          ProgressView("chat.photo.reading").font(.footnote)
        } else if let photoReview {
          photoResult(photoReview)
        } else if !savedImageDraft {
          Button("chat.photo.read", systemImage: "text.viewfinder", action: requestPhotoRead)
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .disabled(composerHasMarkedText)
            .accessibilityIdentifier("chat.photo.read")
        }
      }
      .padding(.horizontal, 12)
      .padding(.top, 6)
    }
    if photoReview?.review == .sensitive {
      Text("chat.photo.sensitive")
        .font(.footnote)
        .padding(.horizontal, 12)
        .accessibilityIdentifier("chat.photo.sensitive")
    }
    if photoFailure {
      Text("chat.photo.failure")
        .font(.footnote)
        .foregroundStyle(PrototypeTheme.secondaryText)
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .accessibilityIdentifier("chat.photo.failure")
    }
    if savedImageDraft {
      Label("chat.photo.saved", systemImage: "checkmark.circle")
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .accessibilityIdentifier("chat.photo.saved")
    }
  }

  @ViewBuilder private func photoResult(_ details: AgentPhotoReview.Details) -> some View {
    switch details.review {
    case .suggestion(let amount, let inflow):
      let visibleAmount = amount.formatted(
        .currency(code: "VND").precision(.fractionLength(0)).locale(locale))
      let description: LocalizedStringKey =
        switch inflow {
        case true?: "chat.photo.inflow \(visibleAmount)"
        case false?: "chat.photo.outflow \(visibleAmount)"
        case nil: "entry.photo.amount \(visibleAmount)"
        }
      Text(description)
        .font(.subheadline)
        .accessibilityIdentifier("chat.photo.suggestion")
    case .needsReview:
      Text("chat.photo.noAmount").font(.subheadline)
        .accessibilityIdentifier("chat.photo.suggestion")
    case .sensitive:
      Text("chat.photo.sensitive").font(.subheadline)
    }

    if let date = details.date {
      LabeledContent("entry.date") {
        Text(date, format: .dateTime.day().month().year().hour().minute())
      }
      .font(.footnote)
    }
    if let description = details.description {
      Text(verbatim: description).font(.footnote)
    }
    if details.review != .sensitive, let saveImageDraft {
      Toggle("chat.photo.keepPreview", isOn: $retainedPreview)
        .font(.footnote)
        .sensoryFeedback(.selection, trigger: retainedPreview)
      Button("chat.photo.save", systemImage: "doc.badge.plus") {
        guard saveImageDraft(details) else {
          photoSaveFailed = true
          PrototypeHaptics.error()
          return
        }
        PrototypeHaptics.success()
        if !retainedPreview { clearPhoto() }
        photoReview = nil
        savedImageDraft = true
      }
      .font(.subheadline.weight(.medium))
      .frame(minHeight: 44)
      .accessibilityIdentifier("chat.photo.save")
    }
  }

  private func requestPhotoRead() {
    guard !composerHasMarkedText, photo != nil, scanID == nil, photoReview == nil else { return }
    composing = false
    composerResetToken = UUID()
    photoFailure = false
    scanID = UUID()
  }

  private func loadPhoto() async {
    guard let selectedPhoto else { return }
    do {
      guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
        let image = await Task.detached(
          priority: .userInitiated,
          operation: {
            AgentPhotoReview.image(from: data)
          }
        ).value
      else {
        if !Task.isCancelled { photoFailure = true }
        return
      }
      try Task.checkCancellation()
      scanID = nil
      photo = image
      photoReview = nil
      photoFailure = false
      retainedPreview = false
      savedImageDraft = false
    } catch {
      if !Task.isCancelled { photoFailure = true }
    }
  }

  private func readPhoto() async {
    guard scanID != nil, let photo else { return }
    do {
      let result = try await AgentPhotoReview.readDetails(photo)
      try Task.checkCancellation()
      if result.review == .sensitive { clearPhoto() }
      photoReview = result
    } catch {
      if Task.isCancelled { return }
      photoFailure = true
    }
    scanID = nil
  }

  private func clearPhoto() {
    selectedPhoto = nil
    scanID = nil
    photo = nil
    photoReview = nil
    photoFailure = false
    retainedPreview = false
    savedImageDraft = false
  }

  @ViewBuilder private func responseActions(_ key: String.LocalizationValue, id: UUID) -> some View
  {
    HStack(spacing: 0) {
      Button {
        #if canImport(UIKit)
          UIPasteboard.general.string = MarkdownProse.plainText(locale.appString(key))
        #endif
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { copiedMessage = id }
        PrototypeHaptics.selection()
        AccessibilityNotification.Announcement(locale.appString("chat.copied")).post()
      } label: {
        responseIcon(copiedMessage == id ? "checkmark" : "document.on.document")
      }
      .accessibilityLabel(Text(copiedMessage == id ? "chat.copied" : "chat.copy"))
      .accessibilityIdentifier("chat.copy")
      reactionButton(true, id: id)
      reactionButton(false, id: id)
    }
    .buttonStyle(.plain)
    .foregroundStyle(PrototypeTheme.secondaryText)
    .task(id: copiedMessage) {
      guard copiedMessage == id else { return }
      try? await Task.sleep(for: .seconds(1))
      if !Task.isCancelled, copiedMessage == id { copiedMessage = nil }
    }
    Text("chat.disclaimer")
      .font(.caption)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("chat.disclaimer")
  }

  private func reactionButton(_ helpful: Bool, id: UUID) -> some View {
    let selected = visibleSession?.reactions[id] == helpful
    return Button {
      store.react(helpful, to: id, automationID: automationID)
      PrototypeHaptics.selection()
    } label: {
      responseIcon(helpful ? "hand.thumbsup" : "hand.thumbsdown", filled: selected)
        .foregroundStyle(selected ? PrototypeTheme.accent : PrototypeTheme.secondaryText)
    }
    .accessibilityLabel(Text(helpful ? "inbox.helpful" : "inbox.unhelpful"))
    .accessibilityIdentifier(helpful ? "chat.helpful" : "chat.unhelpful")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func responseIcon(_ symbol: String, filled: Bool = false) -> some View {
    PrototypeGlyph(symbol: symbol, weight: filled ? .fill : .regular)
      .frame(width: 16, height: 16)
      .frame(width: 44, height: 44)
      .contentShape(Rectangle())
  }

  private func close() {
    #if DEBUG
      store.recordDraftEvent(
        "close.tap", context: String(describing: activeContext), value: editingText)
    #endif
    if composerHasMarkedText {
      pendingClose = true
      deferredNotice = locale.appString("chat.composition.pendingClose")
    } else if let onClose {
      onClose()
    } else {
      dismiss()
    }
  }

  @ViewBuilder private var attachmentControls: some View {
    if let session = visibleSession, let attachment = session.attachment {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
          Label("chat.attachment.label", systemImage: "link")
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("chat.attachment")
          attachmentTitle(attachment)
            .font(.subheadline)
          Spacer(minLength: 0)
          Button {
            if let automationID {
              store.removeAutomationAttachment(id: automationID)
            } else {
              store.removeChatAttachment()
            }
          } label: {
            responseIcon("xmark")
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text("chat.attachment.remove"))
          .disabled(composerHasMarkedText)
          .accessibilityIdentifier("chat.attachment.remove")
        }
        if let replacement = session.pendingReplacement {
          Text("chat.attachment.replacePrompt").font(.caption)
          attachmentTitle(replacement)
          ViewThatFits(in: .horizontal) {
            HStack { replacementActions }
            VStack(alignment: .leading) { replacementActions }
          }
        }
      }
      .padding(.leading, 12)
      .padding(.trailing, 4)
    }
  }

  @ViewBuilder private var replacementActions: some View {
    Button("chat.attachment.replace") {
      resolveAttachment(accept: true)
      PrototypeHaptics.selection()
    }
    .disabled(composerHasMarkedText)
    .accessibilityIdentifier("chat.attachment.replace")
    Button("chat.attachment.keep") {
      resolveAttachment(accept: false)
      PrototypeHaptics.selection()
    }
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
    guard canSend else { return }
    let words = editingText.trimmingCharacters(in: .whitespacesAndNewlines)
    let command = words.firstIndex(where: \.isWhitespace).map { String(words[..<$0]) } ?? words
    if automationID == nil, command == "/automation" || automationMode {
      let instruction =
        command == "/automation"
        ? String(words.dropFirst(command.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        : words
      guard photo == nil, !instruction.isEmpty, instruction.count <= 1_000 else {
        automationError = photo == nil ? "automation.prompt" : "automation.textOnly"
        return
      }
      if cloudAutomationMode {
        if CloudAutomationConfiguration.isAvailable {
          presentCloudDraft(instruction)
        } else {
          manualAutomation = ManualAutomation(title: "", instructions: instruction)
        }
        return
      }
      guard localAutomationAvailable else {
        if localModel != "manual", CloudAutomationConfiguration.isAvailable {
          automationMode = true
          presentCloudDraft(instruction)
        } else {
          manualAutomation = ManualAutomation(title: "", instructions: instruction)
        }
        return
      }
      automationMode = true
      startAutomationRequest(instruction, showMessage: true)
      input.wrappedValue = ""
      composerResetToken = UUID()
      return
    }
    if photo != nil, !savedImageDraft {
      requestPhotoRead()
      return
    }
    let sent: Bool
    if let automationID {
      sent = store.sendAutomation(input.wrappedValue, id: automationID)
    } else {
      sent = store.send(input.wrappedValue)
    }
    if sent {
      PrototypeHaptics.impact()
      input.wrappedValue = ""
      composing = false
      composerResetToken = UUID()
    }
  }

  private func beginAutomation() {
    guard localAutomationAvailable else {
      if localModel != "manual", CloudAutomationConfiguration.isAvailable, !editingText.isEmpty {
        automationMode = true
        presentCloudDraft(editingText)
      } else {
        manualAutomation = ManualAutomation(title: "", instructions: editingText)
      }
      return
    }
    automationMode = true
    if editingText == "/automation" || editingText == "/automation " {
      input.wrappedValue = ""
    } else if editingText.hasPrefix("/automation ") {
      input.wrappedValue = String(editingText.dropFirst("/automation ".count))
    }
    automationError = nil
    composing = true
  }

  private func cancelAutomationIntake() {
    guard !composerHasMarkedText else { return }
    automationMode = false
    cloudAutomationMode = false
    automationAnswers = []
    retryAutomationInput = nil
    automationError = nil
    if editingText == "/automation" {
      input.wrappedValue = ""
    } else if editingText.hasPrefix("/automation ") {
      input.wrappedValue = String(editingText.dropFirst("/automation ".count))
    }
    composerResetToken = UUID()
  }

  private func isLatestDraftMessage(_ message: PrototypeMessage, draftID: String) -> Bool {
    messages.last { candidate in
      if case .automationDraft(let id) = candidate.content { return id == draftID }
      return false
    }?.id == message.id
  }

  private func requestDraftRevision(_ request: String, for id: String) -> Bool {
    guard !automationPending, !composerHasMarkedText, (1...1_000).contains(request.count),
      let draft = reviewDraft, draft.id == id
    else { return false }
    guard let title = draft.customTitle, let instructions = draft.automation?.instructions else {
      automationError = "automation.review.sampleRevisionUnavailable"
      return false
    }
    guard localAutomationAvailable else {
      if localModel != "manual", CloudAutomationConfiguration.isAvailable {
        cloudAutomation = CloudAutomationSheet(
          input: .revise(
            locale: locale.identifier, title: title, instructions: instructions, request: request),
          revisionID: id,
          instruction: request
        )
        return true
      }
      manualAutomation = ManualAutomation(
        automationID: id, title: title, instructions: instructions)
      return true
    }
    startAutomationRequest(request, showMessage: true, revisionID: id)
    return true
  }

  private struct ManualAutomation: Identifiable {
    let id = UUID()
    var automationID: String? = nil
    let title: String
    let instructions: String
  }

  private struct CloudAutomationSheet: Identifiable {
    let id = UUID()
    let input: CloudAutomationInput
    let revisionID: String?
    let instruction: String
  }

  private func presentCloudDraft(_ raw: String) {
    var instruction = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if instruction.hasPrefix("/automation") {
      instruction = String(instruction.dropFirst("/automation".count))
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    guard !instruction.isEmpty, instruction.count <= 1_000 else {
      automationError = instruction.isEmpty ? "automation.prompt" : "automation.textOnly"
      return
    }
    cloudAutomation = CloudAutomationSheet(
      input: .draft(
        locale: locale.identifier,
        answers: Array(automationAnswers.suffix(3)) + [instruction]
      ),
      revisionID: nil,
      instruction: instruction
    )
  }

  private func acceptCloudQuestion(_ question: String, instruction: String) {
    let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !question.isEmpty else {
      automationError = "automation.intakeError"
      retryAutomationInput = instruction
      diagnostics.record(.automationIntakeFailed)
      return
    }
    cloudAutomationMode = true
    store.recordAutomationIntakeQuestion(String(question.prefix(500)))
    automationAnswers.append(contentsOf: [instruction, String(question.prefix(500))])
    diagnostics.record(.automationIntakeQuestion)
  }

  private func acceptCloudDraft(
    _ title: String, instructions: String, revisionID: String?, instruction: String
  ) {
    cloudAutomationMode = false
    if let id = revisionID {
      guard let item = store.item(id), [.draft, .awaitingApproval].contains(item.status),
        let previousTitle = item.customTitle,
        let previousInstructions = item.automation?.instructions,
        store.reviseAutomationText(
          id, previousTitle: previousTitle, previousInstructions: previousInstructions,
          title: title, instructions: instructions)
      else {
        automationError = "automation.review.changed"
        return
      }
      revisingAutomationID = nil
      presentDraftReview(id)
      diagnostics.record(.automationIntakeDraft)
      return
    }
    guard let id = store.appendAutomationDraft(title: title, instructions: instructions) else {
      automationError = "automation.intakeError"
      retryAutomationInput = instruction
      diagnostics.record(.automationIntakeFailed)
      return
    }
    automationAnswers = []
    automationMode = false
    presentDraftReview(id)
    diagnostics.record(.automationIntakeDraft)
  }

  private func saveManualAutomation(_ draft: ManualAutomation, title: String, instructions: String)
    -> Bool
  {
    let id: String
    if let existing = draft.automationID {
      guard
        store.reviseAutomationText(
          existing, previousTitle: draft.title, previousInstructions: draft.instructions,
          title: title, instructions: instructions)
      else { return false }
      id = existing
    } else {
      guard let created = store.appendAutomationDraft(title: title, instructions: instructions)
      else { return false }
      id = created
      automationMode = false
      input.wrappedValue = ""
    }
    presentDraftReview(id)
    return true
  }

  private func startAutomationRequest(
    _ instruction: String, showMessage: Bool, revisionID: String? = nil
  ) {
    retryAutomationInput = nil
    automationError = nil
    automationStage =
      revisionID == nil ? "automation.progress.reading" : "automation.progress.revising"
    revisingAutomationID = revisionID
    automationRequest = instruction
    composing = false
    if showMessage { store.submitAutomationMessage(instruction) }
  }

  private func reviewAutomation(_ instruction: String) async {
    defer {
      automationStage = nil
      automationRequest = nil
    }
    do {
      if let id = revisingAutomationID {
        try await reviseAutomation(id, request: instruction)
        return
      }
      let reply = try await AutomationIntake.review(
        Array(automationAnswers.suffix(4)) + [instruction], in: locale)
      guard !Task.isCancelled else { return }
      switch reply {
      case .question(let question):
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else {
          automationError = "automation.intakeError"
          retryAutomationInput = instruction
          diagnostics.record(.automationIntakeFailed)
          return
        }
        store.recordAutomationIntakeQuestion(String(question.prefix(500)))
        automationAnswers.append(contentsOf: [instruction, String(question.prefix(500))])
        diagnostics.record(.automationIntakeQuestion)
      case .draft(let title, let instructions):
        automationStage = "automation.progress.creating"
        await Task.yield()
        guard !Task.isCancelled else { return }
        guard let id = store.appendAutomationDraft(title: title, instructions: instructions) else {
          automationError = "automation.intakeError"
          retryAutomationInput = instruction
          diagnostics.record(.automationIntakeFailed)
          return
        }
        automationAnswers = []
        automationMode = false
        presentDraftReview(id)
        diagnostics.record(.automationIntakeDraft)
      }
    } catch AutomationIntake.Failure.unavailable {
      if !Task.isCancelled {
        if CloudAutomationConfiguration.isAvailable {
          presentCloudDraft(instruction)
        } else {
          automationError = "automation.unavailable"
          diagnostics.record(.automationIntakeFailed)
        }
      }
    } catch {
      if !Task.isCancelled {
        automationError =
          revisingAutomationID == nil
          ? "automation.intakeError" : "automation.review.revisionFailed"
        retryAutomationInput = instruction
        diagnostics.record(.automationIntakeFailed)
      }
    }
  }

  private func reviseAutomation(_ id: String, request: String) async throws {
    guard let item = store.item(id), [.draft, .awaitingApproval].contains(item.status),
      let title = item.customTitle, let instructions = item.automation?.instructions
    else {
      automationError = "automation.review.changed"
      return
    }
    let revision = try await AutomationIntake.revise(
      title: title, instructions: instructions, request: request, in: locale)
    try Task.checkCancellation()
    guard
      store.reviseAutomationText(
        id, previousTitle: title, previousInstructions: instructions,
        title: revision.title, instructions: revision.instructions)
    else {
      automationError = "automation.review.changed"
      return
    }
    revisingAutomationID = nil
    presentDraftReview(id)
    diagnostics.record(.automationIntakeDraft)
  }

  private func presentSampleQuestions() {
    let frequencyPrompt =
      automationID == nil
      ? locale.appString("chat.questions.prompt.frequency")
      : locale.appString("chat.questions.prompt.automation")
    guard !composerHasMarkedText,
      let frequency = ChatQuestion(
        id: "frequency", prompt: frequencyPrompt,
        mode: .single,
        options: [
          .init(
            id: "weekly", label: locale.appString("chat.questions.frequency.weekly"),
            note: locale.appString("chat.questions.frequency.weekly.note")),
          .init(
            id: "monthly", label: locale.appString("chat.questions.frequency.monthly"),
            note: locale.appString("chat.questions.frequency.monthly.note")),
        ]),
      let detail = ChatQuestion(
        id: "detail", prompt: locale.appString("chat.questions.prompt.detail"),
        mode: .multiple,
        options: [
          .init(
            id: "amount", label: locale.appString("chat.questions.detail.amount"),
            note: locale.appString("chat.questions.detail.amount.note")),
          .init(
            id: "sources", label: locale.appString("chat.questions.detail.sources"),
            note: locale.appString("chat.questions.detail.sources.note")),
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
    var onFocusChange: (Bool) -> Void = { _ in }
    /// When the composer is already expanded, measure wrapping against the compact width
    /// so a short line does not stay expanded only because the field grew wider.
    var measureWidth: CGFloat = 0
    var onLineCountChange: (Int) -> Void = { _ in }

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
      view.isScrollEnabled = false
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

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize?
    {
      guard let width = proposal.width, width > 0, let font = uiView.font else { return nil }
      let inset = uiView.textContainerInset.top + uiView.textContainerInset.bottom
      let measured = uiView.sizeThatFits(
        CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
      let maximum = max(44, (font.lineHeight * 4 + inset).rounded(.up))
      let height = min(maximum, max(44, measured.height))
      uiView.isScrollEnabled = measured.height > maximum + 1
      let lineWidth =
        context.coordinator.parent.measureWidth > 1
        ? context.coordinator.parent.measureWidth : width
      let lines = Self.lineCount(of: uiView, width: lineWidth)
      DispatchQueue.main.async {
        context.coordinator.parent.onLineCountChange(lines)
      }
      return CGSize(width: width, height: height)
    }

    static func lineCount(of view: UITextView, width: CGFloat) -> Int {
      guard let font = view.font, width > 1 else { return 1 }
      let text = view.text ?? ""
      if text.isEmpty { return 1 }
      let usable = max(1, width - view.textContainerInset.left - view.textContainerInset.right)
      let rect = (text as NSString).boundingRect(
        with: CGSize(width: usable, height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: font],
        context: nil)
      // Font leading makes a single line slightly taller than lineHeight.
      if rect.height <= font.lineHeight * 1.45 { return 1 }
      return max(1, Int((rect.height / max(font.lineHeight, 1)).rounded()))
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
        let width = parent.measureWidth > 1 ? parent.measureWidth : textView.bounds.width
        parent.onLineCountChange(ChatComposerTextView.lineCount(of: textView, width: width))
      }

      func textViewDidEndEditing(_ textView: UITextView) {
        ChatComposerTextView.syncComposition(
          from: textView, text: parent.$text, hasMarkedText: parent.hasMarkedText)
        reportFocus(of: textView)
        guard textView.markedTextRange == nil else { return }
        if parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = false }
      }

      func textViewDidBeginEditing(_ textView: UITextView) {
        if !parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = true }
        reportFocus(of: textView)
      }

      private func reportFocus(of textView: UITextView) {
        DispatchQueue.main.async { [weak self, weak textView] in
          guard let textView else { return }
          self?.parent.onFocusChange(textView.isFirstResponder)
        }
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
