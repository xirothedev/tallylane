import SwiftUI
import TallylanePrototype

extension ChatPlaceholderView {
  @ViewBuilder var fileControls: some View {
    if let attachedFile {
      HStack {
        Label(attachedFile.name, systemImage: "doc")
          .font(.subheadline)
        Spacer()
        Button("action.remove", systemImage: "xmark") { self.attachedFile = nil }
          .labelStyle(.iconOnly)
          .accessibilityIdentifier("chat.file.remove")
      }
      .padding(.horizontal, 10)
      .accessibilityIdentifier("chat.file.preview")
      Text("chat.file.local")
        .font(.caption)
        .foregroundStyle(PrototypeTheme.secondaryText)
        .padding(.horizontal, 10)
    }
  }

  func attachChatFile(_ result: Result<URL, Error>) {
    guard case .success(let url) = result else {
      fileFailure = true
      return
    }
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
      values.isRegularFile == true, let size = values.fileSize,
      (1...DocumentAttachmentInput.byteLimit).contains(size)
    else {
      fileFailure = true
      return
    }
    attachedFile = .init(name: url.lastPathComponent, byteCount: size)
  }

  func connectorDisplayName(_ id: String) -> String {
    switch id {
    case "google-drive": locale.appString("connector.google-drive")
    case "google-calendar": locale.appString("connector.google-calendar")
    case "context7": locale.appString("connector.context7")
    default: id
    }
  }

  func recordConnector(_ name: String, available: Bool) {
    appendConversationComponent(.connector(name: name, available: available))
  }

  func recordSkill(_ title: String) {
    appendConversationComponent(.skill(title: title))
  }

  private func appendConversationComponent(_ component: ConversationComponent) {
    if let openThreadID {
      _ = store.appendAgentThreadComponent(component, id: openThreadID)
    } else if automationID == nil {
      _ = store.appendMainChatComponent(component)
    }
  }
}
