import SwiftUI
import TallylanePrototype

struct DocumentsView: View {
  @Environment(PrototypeStore.self) private var store
  @State private var query = ""
  @State private var choosingLocation = false
  @State private var editor: DocumentEditorRequest?
  @State private var pendingLocation: DocumentEditorRequest?
  @State private var creatingProject = false
  @Binding var selectedDocument: UUID?

  var body: some View {
    List {
      if store.personalWorkUnavailable {
        ContentUnavailableView(
          "personal.error.unavailable", systemImage: "externaldrive.badge.exclamationmark")
      } else {
        if !visibleProjects.isEmpty {
          Section("project.list") {
            ForEach(visibleProjects) { project in
              NavigationLink {
                ProjectDetail(id: project.id)
              } label: {
                Label(project.title, systemImage: "folder")
              }
              .accessibilityIdentifier("project.row.\(project.id)")
            }
          }
        }
        if !visibleDocuments.isEmpty {
          Section(query.isEmpty ? "document.list.personal" : "navigation.documents") {
            ForEach(visibleDocuments) { document in
              NavigationLink {
                PersonalDocumentDetail(id: document.id)
              } label: {
                Label(document.title, systemImage: "doc.text")
              }
              .accessibilityIdentifier("document.row.\(document.id)")
            }
          }
        }
        if visibleProjects.isEmpty && visibleDocuments.isEmpty {
          ContentUnavailableView(
            query.isEmpty ? "document.list.empty" : "document.search.empty",
            systemImage: query.isEmpty ? "folder" : "magnifyingglass")
        }
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(MainPageStyle(title: "navigation.documents"))
    .searchable(
      text: $query, placement: .navigationBarDrawer(displayMode: .always),
      prompt: "document.search"
    )
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Menu {
          Button("document.create", systemImage: "doc.badge.plus") { choosingLocation = true }
            .accessibilityIdentifier("document.library.create")
          Button("project.create", systemImage: "folder.badge.plus") { creatingProject = true }
            .accessibilityIdentifier("project.library.create")
        } label: {
          Label("action.add", systemImage: "plus")
        }
        .accessibilityIdentifier("document.library.add")
        .disabled(store.personalWorkUnavailable)
      }
    }
    .navigationDestination(item: $selectedDocument) { id in PersonalDocumentDetail(id: id) }
    .sheet(
      isPresented: $choosingLocation,
      onDismiss: {
        editor = pendingLocation
        pendingLocation = nil
      }
    ) {
      DocumentPicker(mode: .location) { result in
        guard case .location(let projectID) = result else { return }
        pendingLocation = .init(projectID: projectID)
      }
    }
    .sheet(item: $editor) { request in
      DocumentEditor(request: request) { selectedDocument = $0 }
    }
    .sheet(isPresented: $creatingProject) { ProjectEditor() }
  }

  private var visibleProjects: [PersonalProject] {
    store.projects.filter { query.isEmpty || $0.title.localizedStandardContains(query) }
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }

  private var visibleDocuments: [PersonalDocument] {
    store.documents.filter { document in
      if query.isEmpty { return document.projectID == nil }
      return document.title.localizedStandardContains(query)
        || document.body.localizedStandardContains(query)
    }
  }
}

struct DocumentPicker: View {
  enum Mode { case location, link }
  enum Selection {
    case location(UUID?)
    case document(UUID)
  }

  @Environment(\.dismiss) private var dismiss
  @Environment(PrototypeStore.self) private var store
  var mode: Mode
  var excluded: Set<UUID> = []
  let onSelect: (Selection) -> Void
  @State private var query = ""

  var body: some View {
    NavigationStack {
      List {
        switch mode {
        case .location:
          if query.isEmpty
            || storeLocalized("document.list.personal").localizedStandardContains(query)
          {
            Section {
              Button("document.list.personal", systemImage: "person.crop.circle") {
                select(.location(nil))
              }
              .accessibilityIdentifier("document.location.personal")
            }
          }
          let matches = store.projects.filter {
            query.isEmpty || $0.title.localizedStandardContains(query)
          }
          if !matches.isEmpty {
            Section("project.list") {
              ForEach(matches) { project in
                Button(project.title, systemImage: "folder") { select(.location(project.id)) }
              }
            }
          }
        case .link:
          let matches = store.documents.filter {
            !excluded.contains($0.id)
              && (query.isEmpty || $0.title.localizedStandardContains(query))
          }
          if matches.isEmpty {
            ContentUnavailableView("document.search.empty", systemImage: "doc.text.magnifyingglass")
          } else {
            ForEach(matches) { document in
              Button {
                select(.document(document.id))
              } label: {
                VStack(alignment: .leading, spacing: 3) {
                  Label(document.title, systemImage: "doc.text")
                  if let project = store.project(document.projectID) {
                    Text(project.title).foregroundStyle(.secondary).font(.caption)
                  }
                }
              }
              .accessibilityIdentifier("document.link.result.\(document.id)")
            }
          }
        }
      }
      .searchable(
        text: $query, prompt: mode == .location ? "document.location.search" : "document.search"
      )
      .composerToolbar(mode == .location ? "document.location.title" : "document.link") {
        dismiss()
      } confirmation: {
        EmptyView()
      }
    }
    .presentationSizing(.form)
    .presentationDragIndicator(.visible)
  }

  private func select(_ selection: Selection) {
    dismiss()
    onSelect(selection)
  }

  private func storeLocalized(_ key: String) -> String {
    String(localized: String.LocalizationValue(key))
  }
}

struct ProjectDetail: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  let id: UUID
  @State private var editing = false
  @State private var confirmingDelete = false
  @State private var editor: DocumentEditorRequest?
  @State private var creatingTask = false
  @State private var selectedDocument: UUID?
  @State private var personalFailure: String?

  var body: some View {
    content.personalWorkFailureAlert($personalFailure)
  }

  @ViewBuilder private var content: some View {
    if let project = store.project(id) {
      List {
        if !project.summary.isEmpty { Section { MarkdownProse(project.summary) } }
        Section("navigation.work") {
          ForEach(store.visibleWork.filter { $0.taskProperties.projectID == id }) { item in
            NavigationLink {
              WorkDetailView(itemID: item.id)
            } label: {
              WorkRow(item: item)
            }
          }
          Button("dock.task.create", systemImage: "plus") { creatingTask = true }
        }
        Section("navigation.documents") {
          ForEach(store.documents.filter { $0.projectID == id }) { document in
            NavigationLink {
              PersonalDocumentDetail(id: document.id)
            } label: {
              Label(document.title, systemImage: "doc.text")
            }
          }
          Button("document.create", systemImage: "plus") { editor = .init(projectID: id) }
            .accessibilityIdentifier("project.document.create")
        }
      }
      .modifier(CompactDockClearance())
      .navigationTitle(project.title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Menu("navigation.more", systemImage: "ellipsis") {
            Button("project.edit", systemImage: "pencil") { editing = true }
            Button("project.delete", systemImage: "trash", role: .destructive) {
              confirmingDelete = true
            }
            .accessibilityIdentifier("project.delete")
          }
          .accessibilityIdentifier("project.actions")
        }
      }
      .sheet(isPresented: $editing) { ProjectEditor(original: project) }
      .sheet(item: $editor) { request in
        DocumentEditor(request: request) { selectedDocument = $0 }
      }
      .sheet(isPresented: $creatingTask) {
        TaskEditor(projectID: id) { store.createTask($0) != nil }
      }
      .navigationDestination(item: $selectedDocument) { PersonalDocumentDetail(id: $0) }
      .confirmationDialog(
        "project.delete", isPresented: $confirmingDelete, titleVisibility: .visible
      ) {
        Button("project.delete", role: .destructive) {
          if store.deleteProject(id) {
            dismiss()
          } else {
            personalFailure = store.personalWorkFailureMessage
          }
        }
        .accessibilityIdentifier("project.delete.confirm")
      } message: {
        Text("project.delete.details")
      }
    } else {
      ContentUnavailableView("project.unavailable", systemImage: "folder")
    }
  }
}

struct ProjectEditor: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  private let original: PersonalProject?
  var onSave: ((UUID) -> Void)?
  @State private var draft: PersonalProject
  @State private var confirmingDiscard = false
  @State private var saveFailed = false

  init(original: PersonalProject? = nil, onSave: ((UUID) -> Void)? = nil) {
    self.original = original
    self.onSave = onSave
    _draft = State(initialValue: original ?? .init())
  }

  var body: some View {
    NavigationStack {
      Form {
        TextField("project.name", text: $draft.title)
          .accessibilityIdentifier("project.editor.title")
        TextField("entry.note", text: $draft.summary, axis: .vertical).lineLimit(3...7)
        if saveFailed {
          Text(LocalizedStringKey(store.feedbackKey ?? "personal.error.save")).foregroundStyle(.red)
        }
      }
      .composerToolbar(original == nil ? "project.create" : "project.edit", onCancel: cancel) {
        Button(original == nil ? "action.create" : "action.save") {
          if store.saveProject(draft, replacing: original) {
            dismiss()
            onSave?(draft.id)
          } else {
            saveFailed = true
          }
        }
        .accessibilityIdentifier("project.editor.save")
        .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      .composerDiscardConfirmation($confirmingDiscard) { dismiss() }
    }
    .confirmSheetDiscard(when: dirty, onAttempt: cancel)
    .composerSheetPresentation()
  }

  private var dirty: Bool {
    if let original { return original != draft }
    return !draft.title.isEmpty || !draft.summary.isEmpty
  }

  private func cancel() {
    if dirty { confirmingDiscard = true } else { dismiss() }
  }
}
