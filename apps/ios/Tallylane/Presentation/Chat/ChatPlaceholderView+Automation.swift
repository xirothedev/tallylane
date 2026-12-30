import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  func send() {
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
    Task { await deliverCurrentConversation() }
  }

  func deliverCurrentConversation() async {
    guard !sending else { return }
    sending = true
    defer { sending = false }
    let text = input.wrappedValue
    if let openThreadID {
      let sent = store.sendAgentThread(text, id: openThreadID)
      guard sent else { return }
      if let thread = store.agentThread(openThreadID), !thread.status.isTerminal {
        let modelSummary = await AgentFoundationModels.summarizeThread(
          prompt: thread.prompt, reply: text, in: locale)
        _ = AgentThreadRunner.finishThread(
          id: openThreadID, store: store,
          summary: modelSummary ?? locale.appString("chat.thread.scriptedSummary"))
      }
      finishSentMessage()
      return
    }
    if let automationID {
      if store.sendAutomation(text, id: automationID) { finishSentMessage() }
      return
    }
    let assessment = await AgentFoundationModels.classify(prompt: text, in: locale)
    if store.sendMainChatRequest(text, assessment: assessment) { finishSentMessage() }
  }

  func finishSentMessage() {
    PrototypeHaptics.impact()
    input.wrappedValue = ""
    composing = false
    composerResetToken = UUID()
  }
  func beginAutomation() {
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

  func cancelAutomationIntake() {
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

  func isLatestDraftMessage(_ message: PrototypeMessage, draftID: String) -> Bool {
    messages.last { candidate in
      if case .automationDraft(let id) = candidate.content { return id == draftID }
      return false
    }?.id == message.id
  }

  func requestDraftRevision(_ request: String, for id: String) -> Bool {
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

  struct ManualAutomation: Identifiable {
    let id = UUID()
    var automationID: String?
    let title: String
    let instructions: String
  }

  struct CloudAutomationSheet: Identifiable {
    let id = UUID()
    let input: CloudAutomationInput
    let revisionID: String?
    let instruction: String
  }

  func presentCloudDraft(_ raw: String) {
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

  func acceptCloudQuestion(_ question: String, instruction: String) {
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

  func acceptCloudDraft(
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

  func saveManualAutomation(_ draft: ManualAutomation, title: String, instructions: String)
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

  func startAutomationRequest(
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

  func reviewAutomation(_ instruction: String) async {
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
      await applyAutomationReview(reply, instruction: instruction)
    } catch {
      handleAutomationReviewFailure(error, instruction: instruction)
    }
  }

  func applyAutomationReview(
    _ reply: AutomationIntake.Reply, instruction: String
  ) async {
    switch reply {
    case .question(let question):
      acceptReviewedQuestion(question, instruction: instruction)
    case .draft(let title, let instructions):
      await acceptReviewedDraft(title: title, instructions: instructions, instruction: instruction)
    }
  }

  func acceptReviewedQuestion(_ question: String, instruction: String) {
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
  }

  func acceptReviewedDraft(title: String, instructions: String, instruction: String) async {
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

  func handleAutomationReviewFailure(_ error: Error, instruction: String) {
    guard !Task.isCancelled else { return }
    if case AutomationIntake.Failure.unavailable = error {
      if CloudAutomationConfiguration.isAvailable {
        presentCloudDraft(instruction)
      } else {
        automationError = "automation.unavailable"
        diagnostics.record(.automationIntakeFailed)
      }
      return
    }
    automationError =
      revisingAutomationID == nil
      ? "automation.intakeError" : "automation.review.revisionFailed"
    retryAutomationInput = instruction
    diagnostics.record(.automationIntakeFailed)
  }

  func reviseAutomation(_ id: String, request: String) async throws {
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

  func presentSampleQuestions() {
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
