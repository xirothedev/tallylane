import QuickLook
import SwiftUI
import TallylanePrototype

struct PersonalDocumentDetail: View {
  @Environment(PrototypeStore.self) var store
  @Environment(\.dismiss) var dismiss
  @Environment(\.locale) var locale
  @Environment(\.detailChat) var detailChat
  @Environment(\.horizontalSizeClass) var width
  let id: UUID
  @State var editing: DocumentEditorRequest?
  @State var confirmingDelete = false
  @State var previewURL: URL?
  @State var previewDirectory: URL?
  @State var openingPreview = false
  @State var previewTask: Task<Void, Never>?
  @State var attachmentError = false
  @State var personalFailure: String?
  @State var selectedTabID: UUID?
  @State var summaryExpanded = true
  @State var showingTabs = false
  @State var showingShare = false
  @State var showingComments = false
  @State var showingHistory = false
  @State var browserUnavailable = false
  @State var changeRequest = ""
  @State var confirmingChange = false
  @State var presentedChangeThreadID: String?
  @State var addingTab = false
  @State var newTabTitle = ""

  var body: some View {
    Group {
      if let document = store.document(id) {
        artifactPage(document)
      } else {
        ContentUnavailableView("document.unavailable", systemImage: "doc.badge.minus")
      }
    }
    .modifier(CompactDockClearance())
    .privacySensitive()
    .navigationTitle("document.singular")
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $editing) { DocumentEditor(request: $0) }
    .sheet(isPresented: $showingTabs) { tabSheet }
    .sheet(isPresented: $showingShare) { shareSheet }
    .sheet(isPresented: $showingComments) { localNotice("artifact.comments.local") }
    .sheet(isPresented: $showingHistory) { versionSheet }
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
    .confirmationDialog(
      "artifact.change.confirm", isPresented: $confirmingChange, titleVisibility: .visible
    ) {
      Button("artifact.change.openThread") {
        openChangeThread()
      }
      Button("action.close", role: .cancel) {}
    } message: {
      Text("artifact.change.details")
    }
    .sheet(
      isPresented: Binding(
        get: { width == .compact && presentedChangeThreadID != nil },
        set: { if !$0 { presentedChangeThreadID = nil } })
    ) {
      if let presentedChangeThreadID {
        ChatPlaceholderView(
          threadID: presentedChangeThreadID, onClose: { self.presentedChangeThreadID = nil }
        )
        .presentationDetents([.large])
      }
    }
    .personalWorkFailureAlert($personalFailure)
    .alert("document.attachment.unavailable", isPresented: $attachmentError) {
      Button("action.close", role: .cancel) {}
    }
    .alert("artifact.browser.unavailable", isPresented: $browserUnavailable) {
      Button("action.close", role: .cancel) {}
    }
  }

  func openChangeThread() {
    let request = changeRequest.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !request.isEmpty, let document = store.document(id),
      let thread = store.createAgentThread(
        parent: .mainChat, prompt: request, title: document.title)
    else { return }
    _ = store.bindAgentThread(thread.id, to: .artifact(document.id))
    guard store.sendAgentThread(request, id: thread.id) else {
      store.discardAgentThread(thread.id)
      return
    }
    changeRequest = ""
    presentedChangeThreadID = thread.id
    if width != .compact {
      detailChat?.wrappedValue = .thread(thread.id)
    }
  }

}
