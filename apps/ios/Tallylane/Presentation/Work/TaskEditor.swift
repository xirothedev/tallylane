import SwiftUI
import TallylanePrototype

struct TaskEditor: View {
  @Environment(\.locale) private var locale
  @Environment(\.dismiss) private var dismiss
  @Environment(LocalDiagnostics.self) private var diagnostics
  @Environment(PrototypeStore.self) private var store
  private let heading: LocalizedStringKey
  private let editing: Bool
  private let save: (TaskFields) -> Bool
  private let initial: TaskFields
  @State private var properties: TaskProperties
  @State private var labelInput = ""
  @State private var confirmingDiscard = false
  @State private var saveFailure: String?
  @State private var creatingProject = false
  @FocusState private var field: Field?
  private enum Field { case title, note, label }
  @State private var title: String
  @State private var note: String
  @State private var hasDueDate: Bool
  @State private var dueDate: Date
  @State private var status: PrototypeStatus

  init(
    item: PrototypeWorkItem? = nil, projectID: UUID? = nil,
    locale: Locale,
    save: @escaping (TaskFields) -> Bool
  ) {
    heading = item == nil ? "dock.task.create" : "task.edit"
    editing = item != nil
    self.save = save
    let initialTitle =
      item.map {
        $0.customTitle ?? locale.appString(String.LocalizationValue($0.titleKey))
      } ?? ""
    let initialNote =
      item.map {
        $0.customSummary ?? locale.appString(String.LocalizationValue($0.summaryKey))
      } ?? ""
    let initialDate = item?.dueDate
    let initialStatus = item?.status ?? .todo
    var startingProperties = item?.taskProperties ?? .init()
    if item == nil { startingProperties.projectID = projectID }
    initial = TaskFields(
      title: initialTitle, note: initialNote, dueDate: initialDate, status: initialStatus,
      properties: startingProperties)
    _title = State(initialValue: initialTitle)
    _note = State(initialValue: initialNote)
    _hasDueDate = State(initialValue: item?.dueDate != nil)
    _dueDate = State(initialValue: initialDate ?? .now)
    _status = State(initialValue: initialStatus)
    _properties = State(initialValue: startingProperties)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("task.create.title", text: $title)
            .font(.title3.weight(.semibold))
            .focused($field, equals: .title)
            .accessibilityIdentifier("task.editor.title")
          TextField("entry.note", text: $note, axis: .vertical)
            .lineLimit(3...8)
            .focused($field, equals: .note)
            .accessibilityIdentifier("task.editor.note")
        }
        Section {
          statusPicker.accessibilityIdentifier("task.editor.status")
          priorityPicker
          assigneePicker
          projectPicker
          Toggle("task.hasDueDate", isOn: $hasDueDate)
            .sensoryFeedback(.selection, trigger: hasDueDate)
            .accessibilityIdentifier("task.editor.hasDueDate")
          if hasDueDate {
            DatePicker("task.dueDate", selection: $dueDate, displayedComponents: .date)
              .accessibilityIdentifier("task.editor.dueDate")
          }
        }
        Section("task.labels") {
          ForEach(properties.labels, id: \.self) { name in
            HStack {
              Label(name, systemImage: "tag")
              Spacer()
              Button("action.remove", systemImage: "minus.circle") {
                properties.labels.removeAll { $0 == name }
                PrototypeHaptics.selection()
              }
              .labelStyle(.iconOnly)
              .buttonStyle(.borderless)
            }
          }
          HStack {
            TextField("task.labels.add", text: $labelInput)
              .focused($field, equals: .label)
              .onSubmit { addLabel(labelInput) }
            Button("action.add", systemImage: "plus") {
              addLabel(labelInput)
              PrototypeHaptics.selection()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .disabled(!validNewLabel(labelInput))
          }
          if !unusedLabels.isEmpty {
            Menu("task.labels.existing", systemImage: "tag") {
              ForEach(unusedLabels, id: \.self) { name in
                Button(name) {
                  addLabel(name)
                  PrototypeHaptics.selection()
                }
              }
            }
          }
        }
        if let saveFailure {
          Text(LocalizedStringKey(saveFailure)).foregroundStyle(.red)
        }
      }
      .scrollDismissesKeyboard(.interactively)
      .safeAreaInset(edge: .bottom) {
        if field == .title || field == .note {
          ComposerToolStrip {
            Button("composer.keyboard.hide", systemImage: "keyboard.chevron.compact.down") {
              field = nil
            }
            .labelStyle(.iconOnly)
            Menu {
              statusPicker
            } label: {
              Label(LocalizedStringKey(status.titleKey), systemImage: status.symbol)
            }
            Menu {
              priorityPicker
            } label: {
              Label(LocalizedStringKey(properties.priority.titleKey), systemImage: "flag")
            }
            Menu {
              assigneePicker
            } label: {
              Label("task.assignee", systemImage: "person")
            }
            Menu {
              projectPicker
            } label: {
              Label("task.project", systemImage: "folder")
            }
            Button("task.labels", systemImage: "tag") { field = .label }
            Button(
              hasDueDate ? "task.dueDate.clear" : "task.hasDueDate",
              systemImage: "calendar"
            ) {
              hasDueDate.toggle()
              if hasDueDate { field = nil }
            }
          }
          .font(.subheadline)
        }
      }
      .composerToolbar(heading, onCancel: requestCancel) {
        Button(editing ? "action.save" : "action.create") { commit() }
          .fontWeight(.semibold)
          .disabled(!valid)
          .accessibilityIdentifier("task.editor.save")
      }
      .composerDiscardConfirmation($confirmingDiscard) { dismiss() }
      .sheet(isPresented: $creatingProject) {
        ProjectEditor { properties.projectID = $0 }
      }
    }
    .confirmSheetDiscard(when: dirty, onAttempt: requestCancel)
    .composerSheetPresentation()
  }

  private var statusPicker: some View {
    Picker("task.status", selection: $status) {
      ForEach(PrototypeStatus.taskOptions, id: \.self) {
        Label(LocalizedStringKey($0.titleKey), systemImage: $0.symbol).tag($0)
      }
    }
    .sensoryFeedback(.selection, trigger: status)
  }

  private var priorityPicker: some View {
    Picker("task.priority", selection: $properties.priority) {
      ForEach(TaskProperties.Priority.allCases, id: \.self) {
        Text(LocalizedStringKey($0.titleKey)).tag($0)
      }
    }
    .sensoryFeedback(.selection, trigger: properties.priority)
  }

  private var assigneePicker: some View {
    Picker("task.assignee", selection: $properties.assignee) {
      ForEach(TaskProperties.Assignee.allCases, id: \.self) {
        Text(LocalizedStringKey($0.titleKey)).tag($0)
      }
    }
    .sensoryFeedback(.selection, trigger: properties.assignee)
  }

  private var projectPicker: some View {
    Menu {
      Picker("task.project", selection: $properties.projectID) {
        Text("project.none").tag(nil as UUID?)
        ForEach(store.projects) { project in
          ProjectLabel(project: project).tag(Optional(project.id))
        }
      }
      .sensoryFeedback(.selection, trigger: properties.projectID)
      Button("project.create", systemImage: "plus") { creatingProject = true }
    } label: {
      LabeledContent("task.project") {
        if let project = store.project(properties.projectID) {
          ProjectLabel(project: project)
        } else {
          Text("project.none")
        }
      }
    }
  }

  private var unusedLabels: [String] {
    store.taskLabels.filter { label in
      !properties.labels.contains { $0.localizedCaseInsensitiveCompare(label) == .orderedSame }
    }
  }

  private func validNewLabel(_ input: String) -> Bool {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    return (1...40).contains(name.count) && properties.labels.count < 20
      && !properties.labels.contains { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }
  }

  private func addLabel(_ input: String) {
    guard validNewLabel(input) else { return }
    properties.labels.append(input.trimmingCharacters(in: .whitespacesAndNewlines))
    labelInput = ""
  }

  private var fields: TaskFields {
    TaskFields(
      title: title, note: note, dueDate: hasDueDate ? dueDate : nil, status: status,
      properties: properties)
  }

  private var dirty: Bool {
    fields != initial || !labelInput.isEmpty
  }

  private func requestCancel() {
    if dirty { confirmingDiscard = true } else { dismiss() }
  }

  private func commit() {
    if !labelInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      guard validNewLabel(labelInput) else { return }
      addLabel(labelInput)
    }
    if save(fields) {
      PrototypeHaptics.success()
      diagnostics.record(editing ? .taskEdited : .taskCreated)
      dismiss()
    } else {
      PrototypeHaptics.error()
      diagnostics.record(.taskSaveFailed)
      saveFailure = store.personalWorkFailureMessage
      announceActionFeedback(store.personalWorkFailureMessage, locale: locale)
    }
  }

  private var valid: Bool {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    return (1...160).contains(trimmed.count)
      && note.trimmingCharacters(in: .whitespacesAndNewlines).count <= 2_000
      && (labelInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || validNewLabel(labelInput))
  }
}

struct TaskActions: View {
  @Environment(\.locale) private var locale
  @Environment(PrototypeStore.self) private var store
  @Environment(LocalDiagnostics.self) private var diagnostics
  let item: PrototypeWorkItem
  let onFailure: () -> Void
  let onDelete: () -> Void
  @State private var editingTask: PrototypeWorkItem?
  @State private var confirmingDeletion = false

  var body: some View {
    Menu {
      Button("task.edit", systemImage: "pencil") { editingTask = item }
        .accessibilityIdentifier("task.edit")
      Button("task.delete", systemImage: "trash", role: .destructive) {
        confirmingDeletion = true
      }
      .accessibilityIdentifier("task.delete")
    } label: {
      Label("navigation.more", systemImage: "ellipsis")
        .labelStyle(.iconOnly)
        .font(.system(size: 16, weight: .semibold))
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .modifier(GlassControlSurface(shape: Circle(), interactive: true))
    .accessibilityIdentifier("task.actions")
    .sheet(item: $editingTask) { original in
      TaskEditor(item: original, locale: locale) { fields in
        store.editTask(original, fields: fields)
      }
    }
    .confirmationDialog(
      "task.delete.confirm", isPresented: $confirmingDeletion,
      titleVisibility: .visible
    ) {
      Button("task.delete", role: .destructive) {
        if store.deleteTask(item.id) {
          PrototypeHaptics.warning()
          diagnostics.record(.taskDeleted)
          onDelete()
        } else {
          PrototypeHaptics.error()
          onFailure()
        }
      }
      .accessibilityIdentifier("task.delete.confirm")
    }
  }
}
