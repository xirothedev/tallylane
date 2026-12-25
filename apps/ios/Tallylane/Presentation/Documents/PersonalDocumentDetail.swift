import QuickLook
import SwiftUI
import TallylanePrototype

struct PersonalDocumentDetail: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  let id: UUID
  @State private var editing: DocumentEditorRequest?
  @State private var confirmingDelete = false
  @State private var previewURL: URL?
  @State private var previewDirectory: URL?
  @State private var openingPreview = false
  @State private var previewTask: Task<Void, Never>?
  @State private var attachmentError = false
  @State private var personalFailure: String?

  var body: some View {
    Group {
      if let document = store.document(id) {
        List {
          Section {
            Text(document.title)
              .font(.largeTitle.bold())
              .accessibilityAddTraits(.isHeader)
              .accessibilityIdentifier("document.detail.title")
            if let project = store.project(document.projectID) {
              NavigationLink {
                ProjectDetail(id: project.id)
              } label: {
                ProjectLabel(project: project)
              }
            }
            if !document.body.isEmpty {
              MarkdownProse(document.body).textSelection(.enabled)
            }
            BoundThreadList(binding: .artifact(document.id))
          }
          if !document.attachments.isEmpty {
            Section("document.attachments") {
              ForEach(document.attachments) { attachment in
                Button {
                  preview(attachment)
                } label: {
                  LabeledContent {
                    Text(
                      ByteCountFormatter.string(
                        fromByteCount: Int64(attachment.byteCount), countStyle: .file))
                  } label: {
                    Label(attachment.name, systemImage: "paperclip")
                  }
                }
                .disabled(openingPreview)
                .accessibilityIdentifier("document.attachment.\(attachment.id)")
              }
            }
          }
          if !document.linkedDocumentIDs.isEmpty {
            Section("document.links") {
              ForEach(document.linkedDocumentIDs, id: \.self) { id in
                DocumentReference(id: id)
              }
            }
          }
        }
        .toolbar {
          ToolbarItem(placement: .primaryAction) {
            Menu("navigation.more", systemImage: "ellipsis") {
              Button("document.edit", systemImage: "pencil") { editing = .init(editing: document) }
                .accessibilityIdentifier("document.detail.edit")
              Button("document.delete", systemImage: "trash", role: .destructive) {
                confirmingDelete = true
              }
            }
            .accessibilityIdentifier("document.detail.actions")
          }
        }
      } else {
        ContentUnavailableView("document.unavailable", systemImage: "doc.badge.minus")
      }
    }
    .modifier(CompactDockClearance())
    .privacySensitive()
    .navigationTitle("document.singular")
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $editing) { DocumentEditor(request: $0) }
    .quickLookPreview($previewURL)
    .onChange(of: previewURL) { _, url in if url == nil { cleanPreview() } }
    .onDisappear { if previewURL == nil { previewTask?.cancel() } }
    .confirmationDialog(
      "document.delete", isPresented: $confirmingDelete, titleVisibility: .visible
    ) {
      Button("document.delete", role: .destructive) {
        Task {
          if await store.deleteDocument(id) {
            PrototypeHaptics.warning()
            dismiss()
          } else {
            PrototypeHaptics.error()
            personalFailure = store.personalWorkFailureMessage
          }
        }
      }
    } message: {
      Text("document.delete.details")
    }
    .personalWorkFailureAlert($personalFailure)
    .alert("document.attachment.unavailable", isPresented: $attachmentError) {
      Button("action.close", role: .cancel) {}
    }
  }

  private func preview(_ attachment: PersonalDocument.Attachment) {
    openingPreview = true
    previewTask = Task {
      defer { openingPreview = false }
      do {
        let bytes = try await store.attachmentData(attachment.id, in: id)
        try Task.checkCancellation()
        let scratch = try await Task.detached(priority: .userInitiated) {
          try DocumentPreviewCache.stage(bytes, as: attachment.name)
        }.value
        guard !Task.isCancelled else {
          try? FileManager.default.removeItem(at: scratch.directory)
          return
        }
        previewDirectory = scratch.directory
        previewURL = scratch.file
      } catch {
        if !Task.isCancelled { attachmentError = true }
      }
    }
  }

  private func cleanPreview() {
    if let previewDirectory { try? FileManager.default.removeItem(at: previewDirectory) }
    previewDirectory = nil
  }
}

struct DocumentReference: View {
  @Environment(PrototypeStore.self) private var store
  let id: UUID

  var body: some View {
    if let document = store.document(id) {
      NavigationLink {
        PersonalDocumentDetail(id: id)
      } label: {
        Label(document.title, systemImage: "doc.text")
      }
    } else {
      Label("document.unavailable", systemImage: "doc.badge.minus")
        .foregroundStyle(.secondary)
    }
  }
}

struct TaskDocuments: View {
  @Environment(PrototypeStore.self) private var store
  let task: PrototypeWorkItem
  let onFailure: () -> Void
  @State private var picker: PickerKind?
  @State private var pendingEditor: DocumentEditorRequest?
  @State private var pendingLink: UUID?
  @State private var editor: DocumentEditorRequest?

  private enum PickerKind: String, Identifiable {
    case location, link
    var id: Self { self }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("navigation.documents").font(.headline).accessibilityAddTraits(.isHeader)
        Spacer()
        Menu("action.add", systemImage: "plus") {
          Button("document.create", systemImage: "doc.badge.plus") { picker = .location }
          Button("document.link", systemImage: "link") { picker = .link }
        }
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(Text("document.task.add"))
        .accessibilityIdentifier("task.documents.add")
      }
      ForEach(task.documentIDs, id: \.self) { id in
        HStack {
          DocumentReference(id: id)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          Button("document.unlink", systemImage: "minus.circle") {
            if store.setDocumentLink(id, onTask: task.id, linked: false) {
              PrototypeHaptics.selection()
            } else {
              PrototypeHaptics.error()
              onFailure()
            }
          }
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
        }
      }
    }
    .fullScreenCover(
      item: $picker,
      onDismiss: {
        if let pendingEditor {
          editor = pendingEditor
          self.pendingEditor = nil
        }
        if let pendingLink {
          self.pendingLink = nil
          if store.setDocumentLink(pendingLink, onTask: task.id, linked: true) {
            PrototypeHaptics.success()
          } else {
            PrototypeHaptics.error()
            onFailure()
          }
        }
      },
      content: { kind in
        DocumentPicker(
          mode: kind == .location ? .location : .link, excluded: Set(task.documentIDs)
        ) {
          switch $0 {
          case .location(let projectID):
            pendingEditor = .init(projectID: projectID, taskID: task.id)
          case .document(let id):
            pendingLink = id
          }
        }
      }
    )
    .sheet(item: $editor) { DocumentEditor(request: $0) }
  }
}
