import PhotosUI
import SwiftUI
import TallylanePrototype
import UniformTypeIdentifiers

struct DocumentEditorRequest: Identifiable {
  let draft: PersonalDocument
  let original: PersonalDocument?
  var taskID: String?
  var id: UUID { draft.id }

  init(projectID: UUID? = nil, taskID: String? = nil) {
    draft = .init(projectID: projectID)
    self.taskID = taskID
    original = nil
  }

  init(editing document: PersonalDocument) {
    original = document
    draft = document
  }
}

struct DocumentEditor: View {
  @Environment(\.locale) private var locale
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  let request: DocumentEditorRequest
  var onSave: ((UUID) -> Void)?
  @State private var draft: PersonalDocument
  @State private var selection: TextSelection?
  @State private var imported: [DocumentAttachmentInput] = []
  @State private var filePicker = false
  @State private var selectedPhoto: PhotosPickerItem?
  @State private var openingFiles = false
  @State private var saving = false
  @State private var linkPicker = false
  @State private var showingPreview = false
  @State private var confirmingDiscard = false
  @State private var message: String?
  @FocusState private var editingBody: Bool

  init(request: DocumentEditorRequest, onSave: ((UUID) -> Void)? = nil) {
    self.request = request
    self.onSave = onSave
    _draft = State(initialValue: request.draft)
  }

  var body: some View {
    NavigationStack {
      Form {
        TextField("document.title", text: $draft.title)
          .font(.title2.weight(.semibold))
          .accessibilityIdentifier("document.editor.title")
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
      .disabled(saving)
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

  private var tools: some View {
    ComposerToolStrip {
      PhotosPicker(selection: $selectedPhoto, matching: .images) {
        Label("document.add.photo", systemImage: "photo")
      }
      .accessibilityIdentifier("document.editor.photo")
      .disabled(openingFiles)
      Button("document.add.file", systemImage: "paperclip") { filePicker = true }
        .disabled(openingFiles)
        .accessibilityIdentifier("document.editor.import")
      Button("document.link", systemImage: "link") { linkPicker = true }
        .accessibilityIdentifier("document.editor.link")
      if !showingPreview {
        Button("document.format.heading", systemImage: "textformat.size") {
          format(prefix: "## ")
          PrototypeHaptics.selection()
        }
        Button("document.format.list", systemImage: "list.bullet") {
          format(prefix: "- ")
          PrototypeHaptics.selection()
        }
        Button("document.format.bold", systemImage: "bold") {
          format(prefix: "**", suffix: "**")
          PrototypeHaptics.selection()
        }
      }
      Button(
        showingPreview ? "document.edit" : "document.preview",
        systemImage: showingPreview ? "pencil" : "eye"
      ) {
        resignKeyboard()
        showingPreview.toggle()
        PrototypeHaptics.selection()
      }
      .accessibilityIdentifier("document.editor.preview")
      if editingBody {
        Button("composer.keyboard.hide", systemImage: "keyboard.chevron.compact.down") {
          resignKeyboard()
        }
      }
    }
    .labelStyle(.iconOnly)
  }

  private func removable(_ name: String, symbol: String, remove: @escaping () -> Void) -> some View
  {
    HStack {
      Label(name, systemImage: symbol).frame(maxWidth: .infinity, alignment: .leading)
      Button("action.remove", systemImage: "minus.circle", action: remove)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
  }

  private func format(prefix: String, suffix: String = "") {
    let text = draft.body
    let range: Range<String.Index>
    if case .selection(let selected) = selection?.indices {
      range = selected
    } else {
      range = text.endIndex..<text.endIndex
    }
    var body = text
    let lineBreak =
      suffix.isEmpty && range.lowerBound > text.startIndex
        && text[text.index(before: range.lowerBound)] != "\n" ? "\n" : ""
    let offset = text.distance(from: text.startIndex, to: range.lowerBound)
    let replacement = lineBreak + prefix + text[range] + suffix
    body.replaceSubrange(range, with: replacement)
    let characterOffset = offset + replacement.count - suffix.count
    draft.body = body
    selection = TextSelection(
      insertionPoint: body.index(body.startIndex, offsetBy: characterOffset))
    editingBody = true
  }

  private func importFile(_ url: URL) {
    openingFiles = true
    Task {
      defer { openingFiles = false }
      do {
        let input = try await Task.detached(priority: .userInitiated) {
          try readDocumentAttachment(url, managingAccess: true)
        }.value
        append(input)
      } catch {
        message = "document.import.failed"
      }
    }
  }

  private func append(_ input: DocumentAttachmentInput) {
    let total = draft.attachments.reduce(input.bytes.count) { $0 + $1.byteCount }
    guard total <= DocumentAttachmentInput.documentByteLimit, draft.attachments.count < 30 else {
      message = "document.import.limit"
      return
    }
    message = nil
    imported.append(input)
    draft.attachments.append(input.metadata)
  }

  private func commit() {
    guard !saving && !openingFiles else { return }
    resignKeyboard()
    saving = true
    let content = draft
    let files = imported
    Task {
      defer { saving = false }
      if await store.saveDocument(
        content, replacing: request.original, importing: files, linkingTaskID: request.taskID)
      {
        PrototypeHaptics.success()
        dismiss()
        onSave?(content.id)
      } else {
        PrototypeHaptics.error()
        message = store.feedbackKey ?? "personal.error.save"
      }
    }
  }

  private func cancel() {
    if openingFiles || saving { return }
    if draft != request.draft { confirmingDiscard = true } else { dismiss() }
  }
}

private struct ImportedDocumentPhoto: Transferable {
  let input: DocumentAttachmentInput
  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .image) { file in
      try Self(input: readDocumentAttachment(file.file, managingAccess: false))
    }
  }
}

nonisolated private func readDocumentAttachment(_ url: URL, managingAccess: Bool) throws
  -> DocumentAttachmentInput
{
  let hasAccess = managingAccess && url.startAccessingSecurityScopedResource()
  defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
  var coordination: NSError?
  var output: Result<DocumentAttachmentInput, any Error>?
  let coordinator = NSFileCoordinator()
  coordinator.coordinate(readingItemAt: url, options: [], error: &coordination) { file in
    output = Result {
      let attributes = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
      guard attributes.isRegularFile == true, let size = attributes.fileSize,
        (1...DocumentAttachmentInput.byteLimit).contains(size)
      else { throw PersonalWorkError.invalid }
      let handle = try FileHandle(forReadingFrom: file)
      defer { try? handle.close() }
      var data = Data()
      while data.count <= DocumentAttachmentInput.byteLimit,
        let chunk = try handle.read(upToCount: 256 * 1_024), !chunk.isEmpty
      {
        data.append(chunk)
      }
      return try .init(name: url.lastPathComponent, bytes: data)
    }
  }
  if let coordination { throw coordination }
  guard let output else { throw PersonalWorkError.unavailable }
  return try output.get()
}
