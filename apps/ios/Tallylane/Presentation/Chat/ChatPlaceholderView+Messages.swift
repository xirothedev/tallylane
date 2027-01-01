import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  var conversationMessages: some View {
    ForEach(messages) { message in
      messageRow(message)
    }
  }

  @ViewBuilder func messageRow(_ message: PrototypeMessage) -> some View {
    switch message.content {
    case .user(let text):
      userMessage(message, text: text)
    case .questionAnswers(let answers):
      questionAnswersMessage(message, answers: answers)
    #if DEBUG && targetEnvironment(simulator)
      case .codeSampleTotal(let component):
        codeSampleMessage(message, component: component)
    #endif
    case .greeting(let greeting):
      greetingMessage(message, greeting: greeting)
    case .sectionRecap(let recap):
      sectionRecapMessage(message, recap: recap)
    case .automationReply:
      automationReplyMessage(message)
    case .automationIntakeQuestion(let question):
      automationQuestionMessage(message, question: question)
    case .automationDraft(let id):
      automationDraftMessage(message, draftID: id)
    case .sampleReply:
      sampleReplyMessage(message)
    }
  }

  func userMessage(_ message: PrototypeMessage, text: String) -> some View {
    VStack(alignment: .trailing, spacing: 6) {
      Text("chat.you").font(.caption).foregroundStyle(.secondary)
      if let attachment = message.attachment {
        attachmentTitle(attachment)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Text(verbatim: text)
        .padding(Metrics.margin)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
    .id(message.id)
  }

  func questionAnswersMessage(
    _ message: PrototypeMessage, answers: [AskQuestionFlow.Answer]
  ) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(answers.indices, id: \.self) { index in
        let answer = answers[index]
        VStack(alignment: .leading, spacing: 4) {
          Text(verbatim: answer.question).fontWeight(.semibold)
          Text(verbatim: answer.answers.joined(separator: ", "))
        }
      }
    }
    .padding(Metrics.margin)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
    .frame(maxWidth: .infinity, alignment: .trailing)
    .id(message.id)
  }

  #if DEBUG && targetEnvironment(simulator)
    func codeSampleMessage(
      _ message: PrototypeMessage, component: SyntheticCodeBroker.TotalComponent
    ) -> some View {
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
      .padding(Metrics.margin)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
      .overlay(RoundedRectangle(cornerRadius: Metrics.radiusCard).stroke(PrototypeTheme.separator))
      .id(message.id)
    }
  #endif

  func greetingMessage(
    _ message: PrototypeMessage, greeting: ChatVisitPolicy.Greeting
  ) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      switch greeting.kind {
      case .day:
        Text("chat.greeting.day").accessibilityIdentifier("chat.greeting.message")
      case .unfinished:
        Text("chat.greeting.unfinished").accessibilityIdentifier("chat.greeting.message")
      case .dayAndUnfinished:
        Text("chat.greeting.dayAndUnfinished").accessibilityIdentifier("chat.greeting.message")
      }
      if let id = greeting.continuationID, store.canContinueQuestions(id: id) {
        Button("chat.greeting.continue") { _ = store.continueQuestions(id: id) }
          .disabled(composerHasMarkedText)
          .accessibilityIdentifier("chat.greeting.continue")
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .id(message.id)
  }

  func sectionRecapMessage(
    _ message: PrototypeMessage, recap: ConversationSections.Recap
  ) -> some View {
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
  }

  func automationReplyMessage(_ message: PrototypeMessage) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("chat.scripted")
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
      Text("chat.automation.reply")
        .accessibilityIdentifier("chat.automation.reply")
      responseActions("chat.automation.reply", id: message.id)
      questionsDemoButton
    }
    .id(message.id)
  }

  @ViewBuilder func automationQuestionMessage(
    _ message: PrototypeMessage, question: String
  ) -> some View {
    if pendingIntakeQuestion?.id != message.id {
      Text(verbatim: question)
        .accessibilityIdentifier("chat.automation.question")
        .id(message.id)
    }
  }

  @ViewBuilder func automationDraftMessage(
    _ message: PrototypeMessage, draftID: String
  ) -> some View {
    if let draft = store.item(draftID), isLatestDraftMessage(message, draftID: draftID) {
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
  }

  func sampleReplyMessage(_ message: PrototypeMessage) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("chat.scripted")
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("chat.prototype.response")
      MarkdownProse(locale.appString("chat.sampleReply"))
      responseActions("chat.sampleReply", id: message.id)
      questionsDemoButton
      sampleDraftCard
    }
    .id(message.id)
  }

  var questionsDemoButton: some View {
    Button("chat.questions.demo", systemImage: "questionmark.bubble") {
      presentSampleQuestions()
    }
    .disabled(composerHasMarkedText || store.questions(forAutomation: automationID) != nil)
    .accessibilityIdentifier("chat.questions.demo")
  }

  @ViewBuilder var sampleDraftCard: some View {
    if let draft = store.item("chat-draft") {
      VStack(alignment: .leading, spacing: 20) {
        WorkItemTitle(item: draft)
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        DraftSummary(item: draft, showsCitations: true, showsReview: false)
        reviewDraftButton(draft)
      }
      .padding(Metrics.margin)
      .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
      .overlay(RoundedRectangle(cornerRadius: Metrics.radiusCard).stroke(PrototypeTheme.separator))
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.draft")
    }
  }
}

extension ChatPlaceholderView {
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
