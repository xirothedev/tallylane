import PhotosUI
import SwiftUI
import TallylanePrototype
import UniformTypeIdentifiers

struct DocumentEditorRequest: Identifiable {
  let draft: PersonalDocument
  let original: PersonalDocument?
  var taskID: String?
  var id: UUID { draft.id }

  var tabID: UUID?

  init(projectID: UUID? = nil, taskID: String? = nil, kind: ArtifactKind = .document) {
    draft = .init(projectID: projectID, kind: kind)
    self.taskID = taskID
    original = nil
    tabID = draft.tabs.first?.id
  }

  init(editing document: PersonalDocument, tabID: UUID? = nil) {
    original = document
    var draft = document
    draft.normalizeArtifactContent()
    if let tabID, let tab = draft.tabs.first(where: { $0.id == tabID }) {
      draft.body = tab.body
    }
    self.draft = draft
    self.tabID = tabID ?? draft.tabs.first?.id
  }
}

struct DocumentEditor: View {
  @Environment(\.locale) var locale
  @Environment(PrototypeStore.self) var store
  @Environment(\.dismiss) var dismiss
  let request: DocumentEditorRequest
  var onSave: ((UUID) -> Void)?
  @State var draft: PersonalDocument
  @State var selection: TextSelection?
  @State var imported: [DocumentAttachmentInput] = []
  @State var filePicker = false
  @State var selectedPhoto: PhotosPickerItem?
  @State var openingFiles = false
  @State var saving = false
  @State var linkPicker = false
  @State var showingPreview = false
  @State var confirmingDiscard = false
  @State var message: String?
  @FocusState var editingBody: Bool

  init(request: DocumentEditorRequest, onSave: ((UUID) -> Void)? = nil) {
    self.request = request
    self.onSave = onSave
    _draft = State(initialValue: request.draft)
  }

  var body: some View {
    NavigationStack {
      Form {
        Text(LocalizedStringKey(draft.kind.titleKey))
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("artifact.editor.kind")
        TextField("document.title", text: $draft.title)
          .font(.title2.weight(.semibold))
          .accessibilityIdentifier("document.editor.title")
        TextField("artifact.summary", text: $draft.summary, axis: .vertical)
          .lineLimit(2...4)
          .accessibilityIdentifier("artifact.editor.summary")
        if showingPreview {
          MarkdownProse(draft.body)
        } else {
          TextEditor(text: $draft.body, selection: $selection)
            .focused($editingBody)
            .frame(minHeight: 160)
            .overlay(alignment: .topLeading) {
              if draft.body.isEmpty {
                Text("document.body.placeholder")
                  .foregroundStyle(.secondary)
                  .padding(.horizontal, 5)
                  .padding(.vertical, 8)
                  .allowsHitTesting(false)
                  .accessibilityHidden(true)
              }
            }
            .accessibilityLabel(Text("document.body"))
            .accessibilityIdentifier("document.editor.body")
        }
        if !draft.attachments.isEmpty {
          Section("document.attachments") {
            ForEach(draft.attachments) { attachment in
              removable(attachment.name, symbol: "paperclip") {
                draft.attachments.removeAll { $0.id == attachment.id }
                imported.removeAll { $0.metadata.id == attachment.id }
              }
            }
          }
        }
        if !draft.linkedDocumentIDs.isEmpty {
          Section("document.links") {
            ForEach(draft.linkedDocumentIDs, id: \.self) { id in
              removable(
                store.document(id)?.title ?? locale.appString("document.unavailable"),
                symbol: "link"
              ) {
                draft.linkedDocumentIDs.removeAll { $0 == id }
              }
            }
          }
        }
        if openingFiles { ProgressView("document.import.progress") }
        if saving { ProgressView("document.save.progress") }
        if let message { Text(LocalizedStringKey(message)).foregroundStyle(.red) }
      }
      .privacySensitive()
      .disabled(openingFiles)
      .scrollDismissesKeyboard(.interactively)
      .safeAreaInset(edge: .bottom) { tools.disabled(saving) }
      .fileImporter(
        isPresented: $filePicker, allowedContentTypes: [.data], allowsMultipleSelection: false
      ) {
        switch $0 {
        case .success(let urls):
          if let url = urls.first { importFile(url) }
        case .failure:
          message = "document.import.failed"
        }
      }
      .task(id: selectedPhoto) {
        guard let selectedPhoto else { return }
        openingFiles = true
        defer {
          self.selectedPhoto = nil
          openingFiles = false
        }
        do {
          guard
            let file = try await selectedPhoto.loadTransferable(type: ImportedDocumentPhoto.self)
          else { throw PersonalWorkError.invalid }
          guard !Task.isCancelled else { return }
          append(file.input)
        } catch {
          if !Task.isCancelled { message = "document.import.failed" }
        }
      }
      .fullScreenCover(isPresented: $linkPicker) {
        DocumentPicker(mode: .link, excluded: Set(draft.linkedDocumentIDs + [draft.id])) {
          if case .document(let id) = $0 { draft.linkedDocumentIDs.append(id) }
        }
      }
      .composerToolbar(
        request.original == nil ? "document.create" : "document.edit", onCancel: cancel
      ) {
        Button(request.original == nil ? "action.create" : "action.save") { commit() }
          .fontWeight(.semibold)
          .accessibilityIdentifier("document.editor.save")
          .disabled(
            openingFiles || saving
              || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      .composerDiscardConfirmation($confirmingDiscard) { dismiss() }
    }
    .confirmSheetDiscard(
      when: draft != request.draft, blocked: openingFiles || saving, onAttempt: cancel
    )
    .composerSheetPresentation()
  }

}
