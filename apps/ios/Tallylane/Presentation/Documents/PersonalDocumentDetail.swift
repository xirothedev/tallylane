import QuickLook
import SwiftUI
import TallylanePrototype

struct PersonalDocumentDetail: View {
  @Environment(PrototypeStore.self) var store
  @Environment(\.dismiss) var dismiss
  @Environment(\.locale) var locale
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
      Button("artifact.change.openEditor") {
        if let document = store.document(id) {
          editing = .init(editing: document, tabID: selectedTabID)
        }
      }
      Button("action.close", role: .cancel) {}
    } message: {
      Text("artifact.change.details")
    }
    .personalWorkFailureAlert($personalFailure)
    .alert("document.attachment.unavailable", isPresented: $attachmentError) {
      Button("action.close", role: .cancel) {}
    }
    .alert("artifact.browser.unavailable", isPresented: $browserUnavailable) {
      Button("action.close", role: .cancel) {}
    }
  }

}
