import SwiftUI
import TallylanePrototype

struct AutomationReviewQuestion: View {
  @Environment(\.locale) private var locale
  let item: PrototypeWorkItem
  var onRevision: ((String) -> Bool)?
  var onClose: (() -> Void)?
  var revisionPending = false
  var revisionError: LocalizedStringKey?
  @Binding var hasMarkedText: Bool
  @Environment(PrototypeStore.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var approving = false
  @State private var editingFields = false
  @State private var change = ""
  @State private var changeResetToken = UUID()
  @State private var approvalBlocked = false
  @FocusState private var changeFocused: Bool

  init(
    item: PrototypeWorkItem, onRevision: ((String) -> Bool)? = nil, onClose: (() -> Void)? = nil,
    revisionPending: Bool = false, revisionError: LocalizedStringKey? = nil,
    hasMarkedText: Binding<Bool> = .constant(false)
  ) {
    self.item = item
    self.onRevision = onRevision
    self.onClose = onClose
    self.revisionPending = revisionPending
    self.revisionError = revisionError
    _hasMarkedText = hasMarkedText
  }

  var body: some View {
    Group {
      if editingFields {
        DraftEditor(item: item, locale: locale) { editingFields = false }
      } else {
        review
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: editingFields)
    .buttonStyle(.plain)
    .onChange(of: item.automation) { _, _ in resetApproval() }
    .onChange(of: item.sourceIDs) { _, _ in resetApproval() }
    .onChange(of: item.customTitle) { _, _ in resetApproval() }
  }

  /// A storage refusal is not a missing field.
  private var refusalKey: String {
    store.feedbackKey?.hasPrefix("personal.error.") == true
      ? store.personalWorkFailureMessage : "draft.missing"
  }

  private var review: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .top, spacing: 8) {
        Text("automation.review.question")
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("draft.review.question.\(item.id)")
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, onClose == nil ? 0 : 11)
        if let onClose {
          Button("automation.review.later", action: onClose)
            .font(.subheadline.weight(.medium))
            .frame(minWidth: 44, minHeight: 44)
            .disabled(hasMarkedText || revisionPending)
            .accessibilityIdentifier("draft.review.close")
        }
      }

      reviewFields

      Button {
        endRevisionEditing()
        approving.toggle()
        approvalBlocked = false
      } label: {
        AgentQuestionOptionLabel(
          number: 1, title: Text("draft.approve"), note: Text("automation.review.approveNote"),
          selected: approving)
      }
      .disabled(hasMarkedText || revisionPending)
      .accessibilityAddTraits(approving ? .isSelected : [])
      .accessibilityIdentifier("draft.approve.\(item.id)")

      if approving {
        Text(LocalizedStringKey(approvalBlocked ? refusalKey : "draft.mockOnly"))
          .font(.footnote)
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("draft.review.approvalStatus")
        if !approvalBlocked {
          Button {
            store.approve(item.id)
            approvalBlocked = store.item(item.id)?.status != .approvedDemo
            if approvalBlocked {
              PrototypeHaptics.error()
            } else {
              PrototypeHaptics.success()
            }
            announceActionFeedback(
              approvalBlocked ? refusalKey : "feedback.approved", locale: locale)
          } label: {
            Text("draft.confirm.action")
              .font(.subheadline.weight(.semibold))
              .frame(minHeight: 44, alignment: .leading)
              .contentShape(Rectangle())
          }
          .disabled(hasMarkedText || revisionPending)
          .accessibilityIdentifier("approval.confirm")
        }
      }

      Divider()

      if onClose != nil {
        Button {
          endRevisionEditing()
          resetApproval()
          editingFields = true
        } label: {
          manualChoice
        }
        .disabled(hasMarkedText || revisionPending)
        .accessibilityIdentifier("draft.edit.\(item.id)")
      } else {
        DraftEditButton(item: item) {
          manualChoice
        }
      }

      if onRevision != nil {
        Divider()
        revisionComposer
        if let revisionError {
          Text(revisionError)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("draft.revise.error")
        }
      }
    }
  }

  /// Without sample sources, the review is about a data scope.
  private var readsRealData: Bool {
    item.automation != nil && (item.automation?.dataScope != nil || store.sources.isEmpty)
  }

  private var reviewFields: some View {
    VStack(alignment: .leading, spacing: 10) {
      reviewField("automation.review.name") { WorkItemTitle(item: item) }
      reviewField("automation.review.schedule") {
        if let configuration = item.automation {
          Text(LocalizedStringKey(configuration.timing.titleKey))
        } else if let schedule = item.customSchedule {
          Text(verbatim: schedule)
        } else {
          Text(LocalizedStringKey(item.scheduleKey))
        }
      }
      reviewField("draft.instructions.title") {
        if let configuration = item.automation {
          Text(verbatim: configuration.instructions)
        } else {
          Text("draft.instructions.body")
        }
      }
      reviewField(readsRealData ? "draft.scope.title" : "automation.review.sources") {
        if readsRealData, item.automation?.dataScope == nil {
          Text("automation.scope.choose")
        } else {
          AutomationSources(item: item)
        }
      }
      reviewField("automation.review.actions") {
        if let configuration = item.automation {
          ForEach(
            AutomationConfiguration.Action.allCases.filter { configuration.actions.contains($0) },
            id: \.self
          ) {
            Label(LocalizedStringKey($0.titleKey), systemImage: "checkmark")
          }
        } else {
          Text("draft.actions.body")
        }
      }
      if !readsRealData {
        reviewField("draft.scope.title") { Text("automation.scope.review") }
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 12))
    .accessibilityIdentifier("draft.review.fields.\(item.id)")
  }

  private func reviewField<Content: View>(
    _ title: LocalizedStringKey, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title).font(.caption.weight(.semibold)).foregroundStyle(PrototypeTheme.secondaryText)
      content().font(.subheadline)
    }
  }

  private var revisionComposer: some View {
    HStack(spacing: 8) {
      AgentQuestionOptionNumber(number: 3)
      #if canImport(UIKit)
        ChatComposerTextView(
          text: $change, prompt: locale.appString("automation.review.changePrompt"),
          isFocused: $changeFocused, onSubmit: submitRevision, resetToken: changeResetToken,
          hasMarkedText: Binding(
            get: { hasMarkedText },
            set: {
              hasMarkedText = $0
              store.setChatCompositionActive($0)
            }),
          identifier: "draft.revise.prompt"
        )
        .frame(minHeight: 44)
      #else
        TextField("automation.review.changePrompt", text: $change, axis: .vertical)
          .focused($changeFocused)
          .submitLabel(.send)
          .onSubmit(submitRevision)
          .accessibilityIdentifier("draft.revise.prompt")
      #endif
      Button("automation.review.sendChange", systemImage: "arrow.up", action: submitRevision)
        .labelStyle(.iconOnly)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(PrototypeTheme.accent)
        .frame(width: 44, height: 44)
        .background(PrototypeTheme.raised, in: Circle())
        .contentShape(Circle())
        .disabled(!canSubmitRevision)
        .accessibilityIdentifier("draft.revise.send")
    }
    .disabled(revisionPending)
  }

  private var canSubmitRevision: Bool {
    !hasMarkedText && !revisionPending
      && (1...1_000).contains(change.trimmingCharacters(in: .whitespacesAndNewlines).count)
  }

  private func submitRevision() {
    guard canSubmitRevision,
      onRevision?(change.trimmingCharacters(in: .whitespacesAndNewlines)) == true
    else { return }
    resetApproval()
    change = ""
    endRevisionEditing()
  }

  private func endRevisionEditing() {
    changeFocused = false
    changeResetToken = UUID()
  }

  private var manualChoice: some View {
    AgentQuestionOptionLabel(
      number: 2, title: Text("automation.review.fields"),
      note: Text("automation.review.fieldsNote"))
  }

  private func resetApproval() {
    approving = false
    approvalBlocked = false
  }
}
