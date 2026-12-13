import SwiftUI
import TallylanePrototype

struct TaskEditor: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(LocalDiagnostics.self) private var diagnostics
  private let heading: LocalizedStringKey
  private let editing: Bool
  private let save: (String, String, Date?, PrototypeStatus) -> Bool
  @State private var title: String
  @State private var note: String
  @State private var hasDueDate: Bool
  @State private var dueDate: Date
  @State private var status: PrototypeStatus

  init(
    item: PrototypeWorkItem? = nil,
    save: @escaping (String, String, Date?, PrototypeStatus) -> Bool
  ) {
    heading = item == nil ? "dock.task.create" : "task.edit"
    editing = item != nil
    self.save = save
    _title = State(
      initialValue: item.map {
        $0.customTitle ?? String(localized: String.LocalizationValue($0.titleKey))
      } ?? "")
    _note = State(
      initialValue: item.map {
        $0.customSummary ?? String(localized: String.LocalizationValue($0.summaryKey))
      } ?? "")
    _hasDueDate = State(initialValue: item?.dueDate != nil)
    _dueDate = State(initialValue: item?.dueDate ?? .now)
    _status = State(initialValue: item?.status ?? .todo)
  }

  var body: some View {
    NavigationStack {
      Form {
        TextField("task.create.title", text: $title)
          .accessibilityIdentifier("task.editor.title")
        TextField("entry.note", text: $note, axis: .vertical)
          .lineLimit(2...5)
          .accessibilityIdentifier("task.editor.note")
        Section {
          Picker("task.status", selection: $status) {
            ForEach([PrototypeStatus.todo, .inProgress, .completed], id: \.self) {
              Text(LocalizedStringKey($0.titleKey)).tag($0)
            }
          }
          .accessibilityIdentifier("task.editor.status")
          Toggle("task.hasDueDate", isOn: $hasDueDate)
            .accessibilityIdentifier("task.editor.hasDueDate")
          if hasDueDate {
            DatePicker("task.dueDate", selection: $dueDate, displayedComponents: .date)
              .accessibilityIdentifier("task.editor.dueDate")
          }
        }
      }
      .navigationTitle(heading)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("action.save") {
            if save(title, note, hasDueDate ? dueDate : nil, status) {
              diagnostics.record(editing ? .taskEdited : .taskCreated)
              dismiss()
            } else {
              diagnostics.record(.taskSaveFailed)
            }
          }
          .disabled(!valid)
          .accessibilityIdentifier("task.editor.save")
        }
      }
    }
    .presentationSizing(.form)
    .presentationDragIndicator(.visible)
  }

  private var valid: Bool {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    return (1...160).contains(trimmed.count)
      && note.trimmingCharacters(in: .whitespacesAndNewlines).count <= 2_000
  }
}

struct TaskActions: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(LocalDiagnostics.self) private var diagnostics
  let item: PrototypeWorkItem
  let onDelete: () -> Void
  @State private var editing = false
  @State private var confirmingDeletion = false

  var body: some View {
    Menu {
      Button("task.edit", systemImage: "pencil") { editing = true }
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
    .accessibilityIdentifier("task.actions")
    .sheet(isPresented: $editing) {
      TaskEditor(item: item) { title, note, dueDate, status in
        store.editTask(item.id, title: title, note: note, dueDate: dueDate, status: status)
      }
    }
    .confirmationDialog(
      "task.delete.confirm", isPresented: $confirmingDeletion,
      titleVisibility: .visible
    ) {
      Button("task.delete", role: .destructive) {
        if store.deleteTask(item.id) {
          diagnostics.record(.taskDeleted)
          onDelete()
        }
      }
      .accessibilityIdentifier("task.delete.confirm")
    }
  }
}
