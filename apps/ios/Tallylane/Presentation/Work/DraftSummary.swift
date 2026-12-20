import Accessibility
import SwiftUI
import TallylanePrototype

struct DraftSummary: View {
  @Environment(\.locale) private var locale
  let item: PrototypeWorkItem
  var showsProperties = true
  var showsCitations = false
  var showsReview = true
  @Environment(PrototypeStore.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var actionFeedback: (key: String, succeeded: Bool)?

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      if showsProperties { DraftProperties(item: item) }
      if let configuration = item.automation {
        field("draft.instructions.title", Text(verbatim: configuration.instructions))
        field("draft.scope.title", Text("automation.scope.review"))
        ForEach(
          AutomationConfiguration.Action.allCases.filter { configuration.actions.contains($0) },
          id: \.self
        ) {
          Label(LocalizedStringKey($0.titleKey), systemImage: "checkmark")
            .font(.subheadline)
        }
      } else {
        field("draft.instructions.title", Text("draft.instructions.body"))
        field("draft.scope.title", Text("draft.scope.body"))
        field("draft.actions.title", Text("draft.actions.body"))
      }
      if showsCitations { CitationList(sourceIDs: item.sourceIDs, contextID: item.id) }
      if [.draft, .awaitingApproval].contains(item.status) {
        if showsReview {
          AutomationReviewQuestion(item: item)
            .padding(14)
            .background(PrototypeTheme.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(PrototypeTheme.separator))
        }
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 10) { draftButtons }
          VStack(alignment: .leading, spacing: 8) { draftButtons }
        }
        if let actionFeedback {
          Label(
            LocalizedStringKey(actionFeedback.key),
            systemImage: actionFeedback.succeeded
              ? "checkmark.circle.fill" : "exclamationmark.circle"
          )
          .font(.footnote)
          .foregroundStyle(actionFeedback.succeeded ? PrototypeTheme.accent : .primary)
          .accessibilityIdentifier("draft.actionFeedback.\(item.id)")
          .transition(.opacity)
        }
      }
    }
    .onChange(of: item.status) { _, _ in actionFeedback = nil }
  }

  @ViewBuilder private var draftButtons: some View {
    DraftEditButton(item: item) {
      Label("automation.review.fields", systemImage: "slider.horizontal.3")
    }
    if item.status == .approvedDemo {
      Button("draft.run", systemImage: "play") {
        if store.mockRun(item.id) {
          let key =
            item.automation?.actions == [.showInAgent]
            ? "automation.agent.result" : "feedback.ran"
          PrototypeHaptics.success()
          showFeedback(key, succeeded: true)
        } else if let key = store.feedbackKey {
          PrototypeHaptics.error()
          showFeedback(key, succeeded: false)
        }
      }
      .buttonStyle(.bordered)
      .accessibilityIdentifier("draft.run.\(item.id)")
    }
    if [.approvedDemo, .paused].contains(item.status) {
      Button(LocalizedStringKey(item.status == .paused ? "draft.resume" : "draft.pause")) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
          store.togglePause(item.id)
        }
        if let status = store.item(item.id)?.status, status != item.status {
          PrototypeHaptics.impact()
          announceActionFeedback(status.titleKey, locale: locale)
        } else if let key = store.feedbackKey {
          PrototypeHaptics.error()
          showFeedback(key, succeeded: false)
        }
      }
      .buttonStyle(.bordered)
    }
  }

  private func showFeedback(_ key: String, succeeded: Bool) {
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
      actionFeedback = (key, succeeded)
    }
    announceActionFeedback(key, locale: locale)
  }

  private func field(_ title: LocalizedStringKey, _ body: Text) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
      body.foregroundStyle(PrototypeTheme.secondaryText)
    }
  }
}

struct DraftProperties: View {
  let item: PrototypeWorkItem

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      StatusBadge(status: item.status)
        .contentTransition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("draft.status.\(item.id)")
      Label {
        if let configuration = item.automation, configuration.timing != .existing {
          if configuration.timing == .manual {
            Text(LocalizedStringKey(configuration.timing.titleKey))
          } else {
            Text(
              configuration.date,
              format: configuration.timing == .once
                ? .dateTime.day().month().year().hour().minute()
                : .dateTime.weekday(.wide).hour().minute()
            )
            .environment(\.timeZone, TimeZone(identifier: configuration.timeZoneID) ?? .current)
          }
        } else if let schedule = item.customSchedule {
          Text(verbatim: schedule)
        } else {
          Text(LocalizedStringKey(item.scheduleKey))
        }
      } icon: {
        Image(systemName: "calendar")
      }
      .font(.caption.weight(.medium))
      .foregroundStyle(PrototypeTheme.secondaryText)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 12))
  }
}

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
          Button(action: onClose) {
            Label("action.close", systemImage: "xmark")
              .labelStyle(.iconOnly)
              .font(.subheadline.weight(.medium))
              .frame(width: 44, height: 44)
              .contentShape(Rectangle())
          }
          .disabled(hasMarkedText || revisionPending)
          .accessibilityIdentifier("draft.review.close")
        }
      }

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
        Text(approvalBlocked ? "draft.missing" : "draft.mockOnly")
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
              approvalBlocked ? "draft.missing" : "feedback.approved", locale: locale)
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

private struct DraftEditButton<LabelContent: View>: View {
  @Environment(\.locale) private var locale
  let item: PrototypeWorkItem
  @ViewBuilder var label: () -> LabelContent
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showingEditor = false
  @Namespace private var transition

  var body: some View {
    Button {
      showingEditor = true
    } label: {
      label()
    }
    .matchedTransitionSource(id: item.id, in: transition) {
      $0.clipShape(RoundedRectangle(cornerRadius: 22))
    }
    .accessibilityIdentifier("draft.edit.\(item.id)")
    .sheet(isPresented: $showingEditor) {
      let editor = DraftEditor(item: item, locale: locale)
        .composerSheetPresentation()
      if width == .compact && !reduceMotion {
        editor.navigationTransition(.zoom(sourceID: item.id, in: transition))
      } else {
        editor
      }
    }
  }
}

struct DraftEditor: View {
  @Environment(\.locale) private var locale
  private enum Field: String, CaseIterable, Identifiable {
    case title, instructions, schedule, sources, actions

    var id: Self { self }

    var label: LocalizedStringKey {
      switch self {
      case .title: "draft.name"
      case .instructions: "draft.instructions.title"
      case .schedule: "draft.schedule.title"
      case .sources: "draft.scope.title"
      case .actions: "draft.actions.title"
      }
    }

    var prompt: LocalizedStringKey {
      switch self {
      case .title: "automation.field.title.prompt"
      case .instructions: "automation.field.instructions.prompt"
      case .schedule: "automation.field.schedule.prompt"
      case .sources: "automation.field.sources.prompt"
      case .actions: "automation.field.actions.prompt"
      }
    }
  }

  let item: PrototypeWorkItem
  var onInlineClose: (() -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let initialTitle: String
  private let initialConfiguration: AutomationConfiguration
  @State private var confirmingDiscard = false
  @State private var title: String
  @State private var configuration: AutomationConfiguration
  @State private var sources: Set<String>
  private let canKeepExistingSchedule: Bool
  @State private var invalid = false
  @State private var saved = false
  @State private var selectedField: Field?
  @FocusState private var titleFocused: Bool
  @FocusState private var instructionsFocused: Bool
  @AccessibilityFocusState private var validationFocused: Bool

  init(item: PrototypeWorkItem, locale: Locale, onInlineClose: (() -> Void)? = nil) {
    self.item = item
    self.onInlineClose = onInlineClose
    initialTitle =
      item.customTitle
      ?? locale.appString(String.LocalizationValue(item.titleKey))
    _title = State(initialValue: initialTitle)
    canKeepExistingSchedule =
      item.automation?.timing == .existing
      || (item.automation == nil
        && (item.customSchedule != nil || item.scheduleKey != "draft.schedule.missing"))
    initialConfiguration =
      item.automation
      ?? .init(
        instructions: locale.appString("draft.instructions.body"),
        timing: canKeepExistingSchedule ? .existing : .manual,
        date: .now.addingTimeInterval(3600), actions: [.notifyInbox])
    _configuration = State(initialValue: initialConfiguration)
    _sources = State(initialValue: Set(item.sourceIDs))
  }

  var body: some View {
    Group {
      if let onInlineClose {
        inlineEditor(close: onInlineClose)
      } else {
        sheetEditor
      }
    }
    .task(id: saved) {
      guard saved else { return }
      try? await Task.sleep(for: .milliseconds(850))
      guard !Task.isCancelled else { return }
      if let onInlineClose { onInlineClose() } else { dismiss() }
    }
  }

  private var sheetEditor: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        Form {
          Section("draft.edit.fields") {
            fieldControl(.title)
            fieldControl(.instructions)
            fieldControl(.schedule).id(Field.schedule)
          }
          Section("draft.scope.title") {
            fieldControl(.sources).id(Field.sources)
          }
          Section("draft.actions.title") {
            fieldControl(.actions)
          }
          Section {
            Text("draft.edit.notice")
            validationError
          }
        }
        .safeAreaInset(edge: .bottom) {
          if titleFocused || instructionsFocused {
            ComposerToolStrip {
              Button("draft.schedule.title", systemImage: "calendar") {
                hideKeyboard()
                proxy.scrollTo(Field.schedule, anchor: .center)
              }
              Button("draft.scope.title", systemImage: "link") {
                hideKeyboard()
                proxy.scrollTo(Field.sources, anchor: .center)
              }
              Button(
                "composer.keyboard.hide", systemImage: "keyboard.chevron.compact.down",
                action: hideKeyboard)
            }
            .labelStyle(.iconOnly)
          }
        }
        .composerToolbar("automation.edit", onCancel: requestClose) { saveButton }
        .composerDiscardConfirmation($confirmingDiscard) { dismiss() }
      }
    }
    .confirmSheetDiscard(when: dirty, blocked: saved, onAttempt: requestClose)
  }

  private var dirty: Bool {
    title != initialTitle || configuration != initialConfiguration || sources != Set(item.sourceIDs)
  }

  private func hideKeyboard() {
    titleFocused = false
    instructionsFocused = false
  }

  private func requestClose() {
    if saved { return }
    if dirty { confirmingDiscard = true } else { dismiss() }
  }

  private func inlineEditor(close: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Button("action.cancel", systemImage: "chevron.left", action: close)
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
          .accessibilityIdentifier("draft.editor.inline.back")
        Text("automation.review.fields").font(.headline).accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        saveButton
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(PrototypeTheme.accent)
          .frame(minHeight: 44)
      }
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(Field.allCases) { field in
              VStack(alignment: .leading, spacing: 0) {
                Button {
                  withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                    selectedField = selectedField == field ? nil : field
                  }
                } label: {
                  HStack {
                    Text(field.label)
                    Spacer()
                    Image(systemName: selectedField == field ? "chevron.up" : "chevron.down")
                      .font(.caption.weight(.semibold))
                      .foregroundStyle(.secondary)
                      .accessibilityHidden(true)
                  }
                  .font(.subheadline.weight(.medium))
                  .frame(minHeight: 44)
                  .contentShape(Rectangle())
                }
                .accessibilityAddTraits(selectedField == field ? .isSelected : [])
                .accessibilityIdentifier("draft.editor.field.\(field.rawValue)")
                if selectedField == field {
                  VStack(alignment: .leading, spacing: 8) {
                    Text(field.prompt)
                      .font(.footnote)
                      .foregroundStyle(.secondary)
                      .accessibilityIdentifier("draft.editor.prompt.\(field.rawValue)")
                    fieldControl(field)
                      .font(.subheadline)
                  }
                  .padding(10)
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .background(PrototypeTheme.raised.opacity(0.7), in: .rect(cornerRadius: 10))
                  .padding(.bottom, 6)
                }
                if field != .actions { Divider() }
              }
              .id(field)
            }
          }
        }
        .frame(maxHeight: 255)
        .onChange(of: selectedField) { _, field in
          guard let field else { return }
          withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            proxy.scrollTo(field, anchor: .center)
          }
        }
      }
      validationError
    }
    .disabled(saved)
  }

  @ViewBuilder private func fieldControl(_ field: Field) -> some View {
    switch field {
    case .title:
      TextField(field.label, text: $title, axis: .vertical)
        .focused($titleFocused)
        .accessibilityLabel(Text(field.label))
        .accessibilityIdentifier("draft.editor.title")
    case .instructions:
      TextField(field.label, text: $configuration.instructions, axis: .vertical)
        .focused($instructionsFocused)
        .lineLimit(2...6)
        .accessibilityIdentifier("draft.editor.instructions")
    case .schedule:
      Picker(field.label, selection: $configuration.timing) {
        ForEach(
          AutomationConfiguration.Timing.allCases.filter {
            $0 != .existing || canKeepExistingSchedule
          }, id: \.self
        ) { timing in
          Text(LocalizedStringKey(timing.titleKey)).tag(timing)
        }
      }
      .sensoryFeedback(.selection, trigger: configuration.timing)
      .accessibilityIdentifier("draft.editor.schedule")
      if [.once, .weekly].contains(configuration.timing) {
        DatePicker(
          configuration.timing == .weekly ? "automation.weeklyAnchor" : "entry.date",
          selection: $configuration.date, displayedComponents: [.date, .hourAndMinute]
        )
        .environment(\.timeZone, TimeZone(identifier: configuration.timeZoneID) ?? .current)
        .accessibilityIdentifier("draft.editor.date")
      }
    case .sources:
      ForEach(store.sources) { source in
        Toggle(
          LocalizedStringKey(source.titleKey),
          isOn: Binding(
            get: { sources.contains(source.id) },
            set: { if $0 { sources.insert(source.id) } else { sources.remove(source.id) } }
          )
        )
        .sensoryFeedback(.selection, trigger: sources.contains(source.id))
      }
    case .actions:
      ForEach(AutomationConfiguration.Action.allCases, id: \.self) { action in
        Toggle(
          LocalizedStringKey(action.titleKey),
          isOn: Binding(
            get: { configuration.actions.contains(action) },
            set: {
              if $0 {
                configuration.actions.insert(action)
              } else {
                configuration.actions.remove(action)
              }
            }
          )
        )
        .sensoryFeedback(.selection, trigger: configuration.actions.contains(action))
      }
    }
  }

  private var saveButton: some View {
    Button(action: save) {
      if saved {
        Label("action.saved", systemImage: "checkmark").labelStyle(.titleAndIcon)
      } else {
        Text("action.save")
      }
    }
    .disabled(saved)
    .accessibilityIdentifier("draft.editor.save")
  }

  @ViewBuilder private var validationError: some View {
    if invalid {
      Text("draft.validation")
        .foregroundStyle(.red)
        .accessibilityFocused($validationFocused)
    }
  }

  private func save() {
    guard
      store.editAutomation(
        item.id, title: title, configuration: configuration, sourceIDs: sources.sorted()
      )
    else {
      invalid = true
      validationFocused = true
      PrototypeHaptics.error()
      AccessibilityNotification.Announcement(locale.appString("draft.validation")).post()
      return
    }
    invalid = false
    titleFocused = false
    PrototypeHaptics.success()
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { saved = true }
    AccessibilityNotification.Announcement(locale.appString("action.saved")).post()
  }
}
