import Accessibility
import SwiftUI
import TallylanePrototype

extension DraftEditor {
  var sheetEditor: some View {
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

  var dirty: Bool {
    title != initialTitle || configuration != initialConfiguration || sources != Set(item.sourceIDs)
  }

  func hideKeyboard() {
    resignKeyboard()
    titleFocused = false
    instructionsFocused = false
  }

  func requestClose() {
    if saved { return }
    if dirty { confirmingDiscard = true } else { dismiss() }
  }

  func inlineEditor(close: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      inlineHeader(close: close)
      inlineFields
      validationError
    }
    .disabled(saved)
  }

  func inlineHeader(close: @escaping () -> Void) -> some View {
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
  }

  var inlineFields: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Field.allCases) { field in
            inlineField(field)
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
  }

  func inlineField(_ field: Field) -> some View {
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
        .padding(Metrics.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PrototypeTheme.raised.opacity(0.7), in: .rect(cornerRadius: Metrics.radiusCard))
        .padding(.bottom, 6)
      }
      if field != .actions { Divider() }
    }
    .id(field)
  }

  @ViewBuilder func fieldControl(_ field: Field) -> some View {
    switch field {
    case .title:
      titleField
    case .instructions:
      instructionsField
    case .schedule:
      scheduleFields
    case .sources:
      sourceToggles
    case .actions:
      actionToggles
    }
  }

  var titleField: some View {
    TextField(Field.title.label, text: $title, axis: .vertical)
      .focused($titleFocused)
      .accessibilityLabel(Text(Field.title.label))
      .accessibilityIdentifier("draft.editor.title")
  }

  var instructionsField: some View {
    TextField(Field.instructions.label, text: $configuration.instructions, axis: .vertical)
      .focused($instructionsFocused)
      .lineLimit(2...6)
      .accessibilityIdentifier("draft.editor.instructions")
  }

  @ViewBuilder var scheduleFields: some View {
    Picker(Field.schedule.label, selection: $configuration.timing) {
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
  }

  @ViewBuilder var sourceToggles: some View {
    // Without sample sources, the Automation reads real transactions.
    if store.sources.isEmpty {
      AutomationDataScopePicker(selection: $configuration.dataScope)
    } else {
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
    }
  }

  var actionToggles: some View {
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

  var saveButton: some View {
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

  @ViewBuilder var validationError: some View {
    if invalid {
      Text("draft.validation")
        .foregroundStyle(.red)
        .accessibilityFocused($validationFocused)
    }
  }

  func save() {
    guard
      store.editAutomation(
        item.id, title: title, configuration: configuration, sourceIDs: sources.sorted()
      )
    else {
      if store.feedbackKey?.hasPrefix("personal.error.") == true {
        storageFailure = store.personalWorkFailureMessage
        PrototypeHaptics.error()
        return
      }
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
