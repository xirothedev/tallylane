import SwiftUI
import TallylanePrototype

struct DocumentsView: View {
  @Environment(PrototypeStore.self) private var store
  @State private var query = ""
  @State private var choosingLocation = false
  @State private var editor: DocumentEditorRequest?
  @State private var pendingLocation: DocumentEditorRequest?
  @State private var pendingKind: ArtifactKind = .document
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
                CompactRow(
                  symbol: project.icon.symbol, symbolColor: project.tint.color,
                  showsDisclosure: true
                ) {
                  Text(project.title)
                    .font(.subheadline.weight(.semibold))
                    .modifier(CompactRowText())
                }
              }
              .modifier(GroupedRowInsets())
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
                CompactRow(
                  symbol: document.kind.symbol, symbolColor: PrototypeTheme.secondaryText,
                  showsDisclosure: true
                ) {
                  Text(document.title)
                    .font(.subheadline.weight(.semibold))
                    .modifier(CompactRowText(lines: 2))
                  Text(LocalizedStringKey(document.kind.titleKey))
                    .font(.caption)
                    .foregroundStyle(PrototypeTheme.secondaryText)
                }
              }
              .modifier(GroupedRowInsets())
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
    .groupedListStyle()
    .navigationLinkIndicatorVisibility(.hidden)
    .modifier(MainPageStyle(title: "navigation.documents", opensFromPage: true))
    .searchable(
      text: $query, placement: .navigationBarDrawer(displayMode: .always),
      prompt: "document.search"
    )
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Menu {
          Button("document.create", systemImage: "doc.badge.plus") {
            PrototypeHaptics.impact()
            pendingKind = .document
            choosingLocation = true
          }
          .accessibilityIdentifier("document.library.create")
          ForEach(ArtifactKind.allCases.filter { $0 != .document }, id: \.self) { kind in
            Button(LocalizedStringKey(kind.titleKey), systemImage: kind.symbol) {
              PrototypeHaptics.impact()
              pendingKind = kind
              choosingLocation = true
            }
            .accessibilityIdentifier("artifact.library.create.\(kind.rawValue)")
          }
          Button("project.create", systemImage: "folder.badge.plus") {
            PrototypeHaptics.impact()
            creatingProject = true
          }
          .accessibilityIdentifier("project.library.create")
        } label: {
          Label("action.add", systemImage: "plus")
        }
        .accessibilityIdentifier("document.library.add")
        .disabled(store.personalWorkUnavailable)
      }
    }
    .navigationDestination(item: $selectedDocument) { id in PersonalDocumentDetail(id: id) }
    .fullScreenCover(
      isPresented: $choosingLocation,
      onDismiss: {
        editor = pendingLocation
        pendingLocation = nil
      },
      content: {
        DocumentPicker(mode: .location) { result in
          guard case .location(let projectID) = result else { return }
          pendingLocation = .init(projectID: projectID, kind: pendingKind)
        }
      }
    )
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
      return document.matchesSearch(query)
    }
  }
}

extension PersonalProject.Tint {
  var color: Color {
    switch self {
    case .blue: PrototypeTheme.accent
    case .teal: .teal
    case .violet: Color(red: 0.51, green: 0.34, blue: 0.80)
    case .amber: Color(red: 0.72, green: 0.40, blue: 0.12)
    case .rose: .pink
    case .slate: PrototypeTheme.secondaryText
    }
  }

  var label: LocalizedStringKey { LocalizedStringKey("project.tint.\(rawValue)") }
}

struct ProjectLabel: View {
  let project: PersonalProject

  var body: some View {
    Label {
      Text(project.title)
    } icon: {
      PrototypeGlyph(symbol: project.icon.symbol)
        .frame(width: 17, height: 17)
        .foregroundStyle(project.tint.color)
        .accessibilityHidden(true)
    }
  }
}

struct ProjectDetail: View {
  @Environment(\.locale) private var locale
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
              WorkRow(item: item, showsDisclosure: true)
            }
            .modifier(GroupedRowInsets())
          }
          Button("dock.task.create", systemImage: "plus") { creatingTask = true }
        }
        Section("navigation.documents") {
          ForEach(store.documents.filter { $0.projectID == id }) { document in
            NavigationLink {
              PersonalDocumentDetail(id: document.id)
            } label: {
              CompactRow(
                symbol: document.kind.symbol, symbolColor: PrototypeTheme.secondaryText,
                showsDisclosure: true
              ) {
                Text(document.title)
                  .font(.subheadline.weight(.semibold))
                  .modifier(CompactRowText(lines: 2))
              }
            }
            .modifier(GroupedRowInsets())
          }
          Button("document.create", systemImage: "plus") { editor = .init(projectID: id) }
            .accessibilityIdentifier("project.document.create")
        }
      }
      .groupedListStyle()
      .navigationLinkIndicatorVisibility(.hidden)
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
        TaskEditor(projectID: id, locale: locale) { store.createTask($0) != nil }
      }
      .navigationDestination(item: $selectedDocument) { PersonalDocumentDetail(id: $0) }
      .confirmationDialog(
        "project.delete", isPresented: $confirmingDelete, titleVisibility: .visible
      ) {
        Button("project.delete", role: .destructive) {
          if store.deleteProject(id) {
            PrototypeHaptics.warning()
            dismiss()
          } else {
            PrototypeHaptics.error()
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
        Section("project.icon") {
          LazyVGrid(columns: appearanceColumns, spacing: 8) {
            ForEach(PersonalProject.Icon.allCases, id: \.self) { icon in
              appearanceChoice(
                icon.symbol, tint: draft.tint.color,
                label: LocalizedStringKey("project.icon.\(icon.rawValue)"),
                selected: draft.icon == icon
              ) { draft.icon = icon }
              .accessibilityIdentifier("project.icon.\(icon.rawValue)")
            }
          }
        }
        Section("project.tint") {
          LazyVGrid(columns: appearanceColumns, spacing: 8) {
            ForEach(PersonalProject.Tint.allCases, id: \.self) { tint in
              appearanceChoice(
                draft.tint == tint ? "checkmark" : "circle.fill", tint: tint.color,
                label: tint.label, selected: draft.tint == tint
              ) { draft.tint = tint }
              .accessibilityIdentifier("project.tint.\(tint.rawValue)")
            }
          }
        }
        TextField("entry.note", text: $draft.summary, axis: .vertical).lineLimit(3...7)
        if saveFailed {
          Text(LocalizedStringKey(store.feedbackKey ?? "personal.error.save")).foregroundStyle(.red)
        }
      }
      .composerToolbar(original == nil ? "project.create" : "project.edit", onCancel: cancel) {
        Button(original == nil ? "action.create" : "action.save") {
          if store.saveProject(draft, replacing: original) {
            PrototypeHaptics.success()
            dismiss()
            onSave?(draft.id)
          } else {
            PrototypeHaptics.error()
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

  private var appearanceColumns: [GridItem] { [GridItem(.adaptive(minimum: 44))] }

  private func appearanceChoice(
    _ symbol: String, tint: Color, label: LocalizedStringKey, selected: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      PrototypeGlyph(symbol: symbol)
        .frame(width: 18, height: 18)
        .foregroundStyle(tint)
        .frame(width: 44, height: 44)
        .background(tint.opacity(selected ? 0.18 : 0.06), in: .rect(cornerRadius: 12))
        .overlay {
          RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? tint : .clear)
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(label))
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private var dirty: Bool {
    if let original { return original != draft }
    return draft != PersonalProject(id: draft.id)
  }

  private func cancel() {
    if dirty { confirmingDiscard = true } else { dismiss() }
  }
}
