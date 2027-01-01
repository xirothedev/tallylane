import SwiftUI
import TallylanePrototype

extension AppShell {
  func navigationLayout(wide: Bool, width: CGFloat) -> some View {
    HStack(spacing: 0) {
      Group {
        if isRegularWidth && destination == .chat {
          NavigationSplitView(columnVisibility: $columns) {
            sidebar
          } detail: {
            ChatPlaceholderView(
              context: .general, startAutomation: startingAutomation,
              onClose: { selectDestination(previousSelection) })
          }
        } else if wide, destination == .work || destination == .inbox {
          wideLayout
        } else if horizontalSizeClass == .regular {
          NavigationSplitView(columnVisibility: $columns) {
            sidebar
          } detail: {
            navigationContent(wide: false)
              .environment(\.prototypeWide, true)
              .toolbar { ToolbarItem(placement: .primaryAction) { chatButton } }
          }
          .navigationSplitViewStyle(.balanced)
        } else {
          navigationContent(wide: false)
        }
      }
      if wide, let detailChat {
        Divider()
        detailChat.chatView(focusOnOpen: true, onClose: { self.detailChat = nil })
          .id(detailChat)
          .frame(width: min(400, width * 0.36))
          .accessibilityIdentifier("chat.panel")
      }
    }
  }

  var wideLayout: some View {
    NavigationSplitView(columnVisibility: $columns) {
      sidebar
    } content: {
      navigationContent(wide: true)
        .environment(\.prototypeWide, true)
        .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 400)
    } detail: {
      NavigationStack {
        Group {
          switch detail {
          case .work(let id): WorkDetailView(itemID: id, onDelete: selectInitialDetail)
          case .inbox(let id): InboxDetailView(itemID: id)
          case nil:
            ContentUnavailableView(
              "detail.empty.title", systemImage: "sidebar.right",
              description: Text("detail.empty.body"))
          }
        }
        .navigationDestination(for: PrototypeRoute.self) { route in routeContent(route, wide: true)
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { chatButton } }
      }
      .id(detail)
      .environment(\.prototypeWide, true)
    }
    .navigationSplitViewStyle(.balanced)
    .accessibilityIdentifier("prototype.wideLayout")
  }

  @ViewBuilder func navigationContent(wide: Bool) -> some View {
    let selectWork: ((String) -> Void)? = { id in
      if wide { detail = .work(id) } else { workPath.append(.work(id)) }
    }
    let selectInbox: ((String) -> Void)? = { id in
      if wide { detail = .inbox(id) } else { inboxPath.append(.inbox(id)) }
    }
    Group {
      switch destination {
      case .overview:
        overviewStack
      case .work:
        workStack(wide: wide, onSelect: selectWork)
      case .chat:
        ChatPlaceholderView(context: .general, onClose: { selectDestination(previousSelection) })
      case .inbox:
        inboxStack(wide: wide, onSelect: selectInbox)
      case .search:
        searchDestination(wide: wide)
      case .transactions:
        transactionsDestination
      case .documents:
        NavigationStack {
          DocumentsView(selectedDocument: $documentToOpen)
        }
      case .settings:
        NavigationStack { SettingsView() }
      }
    }
  }

  func routeContent(_ route: PrototypeRoute, wide: Bool) -> some View {
    routeView(route, wide: wide)
      .toolbar {
        // A pushed destination replaces the parent toolbar in the two-column layout.
        if isRegularWidth && !wide {
          ToolbarItem(placement: .primaryAction) { chatButton }
        } else if !isRegularWidth, !hasOwnChat(route) {
          ToolbarItem(placement: .topBarTrailing) { compactAgentButton }
        }
      }
  }

  /// Work and Inbox details have a chat button about the item; a second one looks the same.
  private func hasOwnChat(_ route: PrototypeRoute) -> Bool {
    switch route {
    case .work, .inbox: true
    default: false
    }
  }

  @ViewBuilder func routeView(_ route: PrototypeRoute, wide: Bool) -> some View {
    switch route {
    case .work(let id): WorkDetailView(itemID: id)
    case .section(let section):
      WorkSectionView(
        section: section,
        onSelect: { id in
          if wide { detail = .work(id) } else { workPath.append(.work(id)) }
        },
        selectedID: wide ? selectedWorkID : nil)
    case .inbox(let id): InboxDetailView(itemID: id)
    case .documents: DocumentsView(selectedDocument: $documentToOpen)
    case .document(let id): PersonalDocumentDetail(id: id)
    case .project(let id): ProjectDetail(id: id)
    case .transactionReview, .source, .recordedTransaction: transactionRoute(route)
    }
  }

  @ViewBuilder private func transactionRoute(_ route: PrototypeRoute) -> some View {
    switch route {
    case .transactionReview: TransactionReviewView(model: server)
    case .source(let id):
      if let source = store.source(id) { SourceDetailView(source: source) }
    case .recordedTransaction(let id):
      #if DEBUG
        if let record = recordedTransactions.first(where: { $0.id == id }) {
          RecordedTransactionDetail(record: record, store: draftStore) { draftsRevision += 1 }
        }
      #else
        EmptyView()
      #endif
    default: EmptyView()
    }
  }

  var chatButton: some View {
    ChatToolbarButton {
      selectDestination(.chat)
    }
  }

  var selectedWorkID: String? {
    if case .work(let id) = detail { id } else { nil }
  }

  var selectedInboxID: String? {
    if case .inbox(let id) = detail { id } else { nil }
  }
}

/// A product icon in the iPhone top bar.
struct ToolbarGlyphLabel: View {
  let title: LocalizedStringKey
  let symbol: String

  var body: some View {
    // A `Label` loses the size of its custom icon in the navigation bar.
    PrototypeGlyph(symbol: symbol)
      .frame(width: Metrics.dockGlyph, height: Metrics.dockGlyph)
      .frame(minWidth: Metrics.rowMin, minHeight: Metrics.rowMin)
      .contentShape(Rectangle())
      .accessibilityLabel(Text(title))
  }
}

struct ChatToolbarButton: View {
  @Environment(\.colorScheme) private var colorScheme
  let action: () -> Void

  var body: some View {
    let button = Button(action: action) {
      PrototypeGlyph(symbol: AppDestination.chat.symbol)
        .frame(width: 18, height: 18)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    .tint(colorScheme == .dark ? .white : .black)
    .accessibilityLabel(Text("navigation.chat"))
    .accessibilityIdentifier("chat.open")
    .id(colorScheme)
    if #available(iOS 26.0, *) {
      button.buttonStyle(.glass)
    } else {
      button.buttonStyle(.bordered)
    }
  }
}
