import SwiftUI
import TallylanePrototype

extension PersonalDocumentDetail {
  var tabSheet: some View {
    NavigationStack {
      List {
        if let document = store.document(id) {
          ForEach(document.tabs) { tab in
            Button {
              selectedTabID = tab.id
              showingTabs = false
            } label: {
              HStack {
                Text(
                  verbatim: tab.title.isEmpty ? locale.appString("artifact.tab.default") : tab.title
                )
                Spacer()
                if tab.id == (selectedTabID ?? document.tabs.first?.id) {
                  Image(systemName: "checkmark")
                }
              }
              .frame(minHeight: 44)
            }
            .accessibilityIdentifier("artifact.tab.\(tab.id)")
          }
          Button("artifact.tab.new") { addingTab = true }
            .accessibilityIdentifier("artifact.tab.new")
        }
      }
      .navigationTitle("artifact.tabs")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close") { showingTabs = false }
        }
      }
      .alert("artifact.tab.new", isPresented: $addingTab) {
        TextField("artifact.tab.name", text: $newTabTitle)
        Button("action.create") { Task { await addTab() } }
        Button("action.close", role: .cancel) { newTabTitle = "" }
      }
    }
    .presentationDetents([.medium])
  }

  var shareSheet: some View {
    NavigationStack {
      List {
        Button("artifact.share.privateLink") {}
          .disabled(true)
          .accessibilityIdentifier("artifact.share.privateLink")
        Text("artifact.share.privateUnavailable")
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
        TextField("artifact.share.invite", text: .constant(""))
          .disabled(true)
          .accessibilityIdentifier("artifact.share.invite")
        LabeledContent("artifact.share.owner", value: locale.appString("artifact.owner.you"))
        LabeledContent(
          "artifact.share.visibility", value: locale.appString("artifact.share.onlyYou"))
        if let document = store.document(id) {
          ShareLink(item: exportText(document)) {
            Label("artifact.share.export", systemImage: "square.and.arrow.down")
          }
          .accessibilityIdentifier("artifact.share.export")
        }
      }
      .navigationTitle(store.document(id)?.title ?? locale.appString("document.singular"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close") { showingShare = false }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  var versionSheet: some View {
    NavigationStack {
      List {
        if let document = store.document(id) {
          LabeledContent("artifact.history.updated") {
            Text(document.updatedAt, format: .dateTime.day().month().year().hour().minute())
          }
        }
        Text("artifact.history.local")
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
      }
      .navigationTitle("artifact.history")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close") { showingHistory = false }
        }
      }
    }
    .presentationDetents([.medium])
  }

  func localNotice(_ key: LocalizedStringKey) -> some View {
    NavigationStack {
      Text(key)
        .padding(20)
        .navigationTitle("artifact.comments")
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("action.close") { showingComments = false }
          }
        }
    }
    .presentationDetents([.medium])
  }

  func tabTitle(_ document: PersonalDocument) -> String {
    let tab = document.tabs.first { $0.id == selectedTabID } ?? document.tabs.first
    if let tab, !tab.title.isEmpty { return tab.title }
    return locale.appString("artifact.tab.default")
  }

  func ownerLabel(_ document: PersonalDocument) -> String {
    document.ownerName.isEmpty ? locale.appString("artifact.owner.you") : document.ownerName
  }

  func exportText(_ document: PersonalDocument) -> String {
    let tab = document.body(forTab: selectedTabID)
    if document.summary.isEmpty { return "\(document.title)\n\n\(tab)" }
    return "\(document.title)\n\n\(document.summary)\n\n\(tab)"
  }

  func addTab() async {
    guard var document = store.document(id) else { return }
    let title = newTabTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    newTabTitle = ""
    guard document.tabs.count < 12 else { return }
    let tab = ArtifactTab(title: title)
    document.tabs.append(tab)
    let original = store.document(id)
    if await store.saveDocument(document, replacing: original) {
      selectedTabID = tab.id
      showingTabs = false
    } else {
      personalFailure = store.personalWorkFailureMessage
    }
  }

}
