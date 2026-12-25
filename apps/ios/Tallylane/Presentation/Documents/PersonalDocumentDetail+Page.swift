import SwiftUI
import TallylanePrototype

extension PersonalDocumentDetail {
  func artifactPage(_ document: PersonalDocument) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        tabChip(document)
        Text(document.title)
          .font(.largeTitle.bold())
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("document.detail.title")
        metadataChips(document)
        if let project = store.project(document.projectID) {
          NavigationLink {
            ProjectDetail(id: project.id)
          } label: {
            ProjectLabel(project: project)
          }
        }
        summaryBlock(document)
        ArtifactBodyView(document: document, tabID: selectedTabID ?? document.tabs.first?.id)
          .accessibilityIdentifier("artifact.detail.body")
        attachmentList(document)
        linkList(document)
        BoundThreadList(binding: .artifact(document.id))
      }
      .padding(20)
      .padding(.bottom, 88)
    }
    .background(PrototypeTheme.canvas)
    .overlay(alignment: .bottomTrailing) { editButton(document) }
    .safeAreaInset(edge: .bottom) { changeComposer }
    .toolbar { artifactToolbar(document) }
    .onAppear {
      if selectedTabID == nil { selectedTabID = document.tabs.first?.id }
    }
  }

  func tabChip(_ document: PersonalDocument) -> some View {
    Button {
      showingTabs = true
    } label: {
      HStack(spacing: 4) {
        Text(verbatim: tabTitle(document))
        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
      }
      .font(.subheadline.weight(.medium))
      .padding(.horizontal, 12)
      .frame(minHeight: 44)
      .background(PrototypeTheme.raised, in: Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("artifact.tab.menu")
  }

  func metadataChips(_ document: PersonalDocument) -> some View {
    HStack(spacing: 8) {
      Text(document.updatedAt, format: .dateTime.day().month().year())
        .font(.caption)
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
        .background(PrototypeTheme.raised, in: Capsule())
        .accessibilityIdentifier("artifact.detail.date")
      Text(ownerLabel(document))
        .font(.caption)
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
        .background(PrototypeTheme.raised, in: Capsule())
        .accessibilityIdentifier("artifact.detail.owner")
    }
  }

  @ViewBuilder func summaryBlock(_ document: PersonalDocument) -> some View {
    if !document.summary.isEmpty {
      Button {
        summaryExpanded.toggle()
      } label: {
        HStack {
          Text("artifact.summary").font(.headline)
          Spacer()
          Image(systemName: summaryExpanded ? "chevron.up" : "chevron.down")
        }
        .frame(minHeight: 44)
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("artifact.detail.summary")
      if summaryExpanded {
        Text(document.summary).font(.body)
      }
    }
  }

  @ViewBuilder func attachmentList(_ document: PersonalDocument) -> some View {
    if !document.attachments.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text("document.attachments").font(.headline)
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
            .frame(minHeight: 44)
          }
          .disabled(openingPreview)
          .accessibilityIdentifier("document.attachment.\(attachment.id)")
        }
      }
    }
  }

  @ViewBuilder func linkList(_ document: PersonalDocument) -> some View {
    if !document.linkedDocumentIDs.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text("document.links").font(.headline)
        ForEach(document.linkedDocumentIDs, id: \.self) { linked in
          DocumentReference(id: linked)
        }
      }
    }
  }

  func editButton(_ document: PersonalDocument) -> some View {
    Button {
      editing = .init(editing: document, tabID: selectedTabID)
    } label: {
      Image(systemName: "pencil")
        .font(.body.weight(.semibold))
        .frame(width: 44, height: 44)
        .background(.regularMaterial, in: Circle())
    }
    .padding(.trailing, 20)
    .padding(.bottom, 72)
    .accessibilityLabel(Text("document.edit"))
    .accessibilityIdentifier("artifact.detail.pencil")
  }

  var changeComposer: some View {
    HStack(spacing: 8) {
      TextField("artifact.change.placeholder", text: $changeRequest)
        .textFieldStyle(.plain)
        .accessibilityIdentifier("artifact.change.request")
      Button("artifact.change.send") {
        confirmingChange = true
      }
      .disabled(changeRequest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      .accessibilityIdentifier("artifact.change.send")
    }
    .padding(.horizontal, 14)
    .frame(minHeight: 48)
    .background(.regularMaterial, in: Capsule())
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
  }

  @ToolbarContentBuilder func artifactToolbar(_ document: PersonalDocument)
    -> some ToolbarContent
  {
    ToolbarItem(placement: .primaryAction) {
      HStack(spacing: 4) {
        Button {
          showingComments = true
        } label: {
          Image(systemName: "bubble.left")
        }
        .accessibilityLabel(Text("artifact.comments"))
        .accessibilityIdentifier("artifact.detail.comments")
        Button {
          showingShare = true
        } label: {
          Image(systemName: "square.and.arrow.up")
        }
        .accessibilityLabel(Text("artifact.share"))
        .accessibilityIdentifier("artifact.detail.share")
        Menu("navigation.more", systemImage: "ellipsis") {
          Button("document.edit", systemImage: "pencil") {
            editing = .init(editing: document, tabID: selectedTabID)
          }
          .accessibilityIdentifier("document.detail.edit")
          Button("artifact.openBrowser", systemImage: "safari") { browserUnavailable = true }
            .accessibilityIdentifier("artifact.menu.browser")
          Button("artifact.comments", systemImage: "bubble.left") { showingComments = true }
            .accessibilityIdentifier("artifact.menu.comments")
          Button("artifact.history", systemImage: "clock.arrow.circlepath") {
            showingHistory = true
          }
          .accessibilityIdentifier("artifact.menu.history")
          Button("document.delete", systemImage: "trash", role: .destructive) {
            confirmingDelete = true
          }
        }
        .accessibilityIdentifier("document.detail.actions")
      }
    }
  }

  func preview(_ attachment: PersonalDocument.Attachment) {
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

  func cleanPreview() {
    if let previewDirectory { try? FileManager.default.removeItem(at: previewDirectory) }
    previewDirectory = nil
  }
}
