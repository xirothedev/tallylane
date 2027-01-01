import PhotosUI
import SwiftUI
import TallylanePrototype
import UniformTypeIdentifiers

extension DocumentEditor {
  var tools: some View {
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

  func removable(_ name: String, symbol: String, remove: @escaping () -> Void) -> some View {
    HStack {
      Label(name, systemImage: symbol).frame(maxWidth: .infinity, alignment: .leading)
      Button("action.remove", systemImage: "minus.circle", action: remove)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
  }

  func format(prefix: String, suffix: String = "") {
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

  func importFile(_ url: URL) {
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

  func append(_ input: DocumentAttachmentInput) {
    let total = draft.attachments.reduce(input.bytes.count) { $0 + $1.byteCount }
    guard total <= DocumentAttachmentInput.documentByteLimit, draft.attachments.count < 30 else {
      message = "document.import.limit"
      return
    }
    message = nil
    imported.append(input)
    draft.attachments.append(input.metadata)
  }

  func commit() {
    guard !saving && !openingFiles else { return }
    resignKeyboard()
    editingBody = false
    saving = true
    var content = draft
    content.normalizeArtifactContent()
    if let tabID = request.tabID, let index = content.tabs.firstIndex(where: { $0.id == tabID }) {
      content.tabs[index].body = content.body
    } else if !content.tabs.isEmpty {
      content.tabs[0].body = content.body
    }
    if content.tabs.first?.id != request.tabID, let first = content.tabs.first {
      content.body = first.body
    }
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

  func cancel() {
    if openingFiles || saving { return }
    if draft != request.draft { confirmingDiscard = true } else { dismiss() }
  }
}

struct ImportedDocumentPhoto: Transferable {
  let input: DocumentAttachmentInput
  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .image) { file in
      try Self(input: readDocumentAttachment(file.file, managingAccess: false))
    }
  }
}

nonisolated func readDocumentAttachment(_ url: URL, managingAccess: Bool) throws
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
