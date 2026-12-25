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
    case .source, .project, .recordedTransaction, .section:
      Text("chat.deeplink.unavailable")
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
