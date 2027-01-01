import SwiftUI
import TallylanePrototype

extension ChatPlaceholderView {
  func deepLink(for binding: ThreadBinding) -> DeepLink {
    switch binding {
    case .work(let id): .work(id)
    case .inbox(let id): .inbox(id)
    case .artifact(let id): .artifact(id)
    }
  }

  @ViewBuilder func boundDestination(_ route: PrototypeRoute) -> some View {
    switch route {
    case .work(let id):
      WorkDetailView(itemID: id)
    case .inbox(let id):
      InboxDetailView(itemID: id)
    case .document(let id):
      PersonalDocumentDetail(id: id)
    case .documents, .source, .project, .recordedTransaction, .section, .transactionReview:
      Text("chat.deeplink.unavailable")
    }
  }

  @ViewBuilder func threadArtifactCards(_ thread: AgentThread) -> some View {
    let artifacts = thread.bindings.compactMap { record -> PersonalDocument? in
      guard case .artifact(let id) = record.binding, record.availability == .available
      else { return nil }
      return store.document(id)
    }
    if !artifacts.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        ForEach(artifacts) { document in
          ArtifactCard(document: document) { boundRoute = .document(document.id) }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.thread.artifacts")
    }
  }

  func route(for link: DeepLink) -> PrototypeRoute? {
    switch link {
    case .work(let id): .work(id)
    case .inbox(let id): .inbox(id)
    case .artifact(let id): .document(id)
    case .source(let id): .source(id)
    case .web: nil
    }
  }
}
