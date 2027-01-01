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
  var threadID: String?
  var embedded = false
  var focusOnOpen: Bool = false
  var startAutomation = false
  var onClose: (() -> Void)?
  @Environment(PrototypeStore.self) var store
  @Environment(LocalDiagnostics.self) var diagnostics
  @Environment(\.openMainTriggerInbox) var openTriggerInbox
  @Environment(\.saveAgentImageDraft) var saveImageDraft
  @Environment(\.dismiss) var dismiss
  @Environment(\.scenePhase) var scenePhase
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @Environment(\.horizontalSizeClass) var horizontalSizeClass
  @Environment(\.locale) var locale
  @State var activeContext: ChatContext
  @State var editingText = ""
  @State var composerResetToken = UUID()
  @State var composerHasMarkedText = false
  @State var pendingContextSwitch: ChatContext?
  @State var pendingClose = false
  @State var confirmingDelete = false
  @State var deferredNotice: String?
  @State var showsAttachmentPicker = false
  @State var savingImageDraft = false
  @State var composerExpanded = false
  @State var composerEditorWidth: CGFloat = 0
  @State var reviewDraftID: String?
  @State var copiedMessage: UUID?
  @State var selectingPhoto = false
  @State var selectedPhoto: PhotosPickerItem?
  @State var photo: CGImage?
  @State var scanID: UUID?
  @State var photoReview: AgentPhotoReview.Details?
  @State var photoFailure = false
  @State var retainedPreview = false
  @State var savedImageDraft = false
  @State var photoSaveFailed = false
  @State var photoSaveFailureKey = "transaction.storage.error"
  @State var automationAnswers: [String] = []
  @State var automationMode = false
  @State var automationRequest: String?
  @State var revisingAutomationID: String?
  @State var automationStage: LocalizedStringKey?
  @State var retryAutomationInput: String?
  @State var manualAutomation: ManualAutomation?
  @State var cloudAutomation: CloudAutomationSheet?
  @State var cloudAutomationMode = false
  @AppStorage("automation.localModel") var localModel = "apple"
  @AppStorage("agent.preferredTip") var preferredTip = ""
  var automationPending: Bool { automationRequest != nil }
  var localAutomationAvailable: Bool {
    localModel == "apple" && AutomationIntake.isAvailable(in: locale)
  }
  @State var automationError: LocalizedStringKey?
  @State var showsThreadList = false
  @State var openThreadID: String?
  @State var presentedThreadID: String?
  @State var boundRoute: PrototypeRoute?
  @State var showsPlusMenu = false
  @State var showsConnectors = false
  @State var showsSkills = false
  @State var selectingFile = false
  @State var attachedFile: ChatFileAttachment?
  @State var fileFailure = false
  @State var sending = false
  @AccessibilityFocusState var panelFocused: Bool

  init(
    context: ChatContext = .general,
    automationID: String? = nil,
    threadID: String? = nil,
    embedded: Bool = false,
    focusOnOpen: Bool = false,
    startAutomation: Bool = false,
    onClose: (() -> Void)? = nil
  ) {
    self.context = context
    self.automationID = automationID
    self.threadID = threadID
    self.embedded = embedded
    self.focusOnOpen = focusOnOpen
    self.startAutomation = startAutomation
    self.onClose = onClose
    _openThreadID = State(initialValue: threadID)
    _activeContext = State(initialValue: context)
  }

  var input: Binding<String> {
    Binding(
      get: { editingText },
      set: {
        editingText = $0
        #if DEBUG
          store.recordDraftEvent(
            "binding.set", context: String(describing: activeContext), value: $0)
        #endif
        if let openThreadID {
          store.setAgentThreadDraft($0, id: openThreadID)
        } else if let automationID {
          store.setAutomationDraft($0, id: automationID)
        } else {
          store.setDraft($0, for: activeContext)
        }
      }
    )
  }
  var messages: [PrototypeMessage] {
    if let openThreadID { return store.agentThreadMessages(id: openThreadID) }
    if let automationID { return store.automationMessages(id: automationID) }
    return store.messages(for: activeContext)
  }
  var reviewDraft: PrototypeWorkItem? {
    guard !automationMode, let reviewDraftID,
      let draft = store.item(reviewDraftID), [.draft, .awaitingApproval].contains(draft.status)
    else { return nil }
    return draft
  }
  var questionFlow: AskQuestionFlow? { store.questions(forAutomation: automationID) }
  var activeMention: ChatMentionQuery? {
    guard !composerHasMarkedText, reviewDraft == nil else { return nil }
    return ChatMentionQuery(draft: editingText)
  }

  var hasComposerExtension: Bool {
    (!composerHasMarkedText && showsAttachmentPicker) || activeMention != nil
  }

  var composerPrompt: String.LocalizationValue {
    if pendingIntakeQuestion != nil { return "automation.intake.answer" }
    if automationMode { return "automation.composer.prompt" }
    if openThreadID != nil { return "chat.thread.reply" }
    return "chat.prompt"
  }
  var pendingIntakeQuestion: PrototypeMessage? {
    guard automationMode, !automationPending, let last = messages.last,
      case .automationIntakeQuestion = last.content
    else { return nil }
    return last
  }
  var hasConversationContent: Bool {
    messages.contains { message in
      if case .greeting = message.content { return false }
      return true
    }
  }
  var visibleSession: UnifiedChatSession? {
    if let openThreadID { return store.agentThreadSession(id: openThreadID) }
    if let automationID { return store.automationSession(id: automationID) }
    return store.chatSession
  }
  var attachmentIsReady: Bool {
    guard let visibleSession, visibleSession.pendingReplacement == nil else { return false }
    if let openThreadID { return store.agentThreadAttachmentAvailable(id: openThreadID) }
    if let automationID { return store.automationAttachmentAvailable(id: automationID) }
    return store.chatAttachmentAvailable
  }
  @FocusState var composing: Bool
  @State var nativeComposerFocused = false

  var body: some View {
    chatScreen
  }
}
