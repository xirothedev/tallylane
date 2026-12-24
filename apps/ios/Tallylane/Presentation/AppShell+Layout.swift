import SwiftUI
import TallylanePrototype
import UIKit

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

  var sidebar: some View {
    let pinsSearchAndSettings = UIDevice.current.userInterfaceIdiom == .pad
    return List(selection: Binding(get: { selection }, set: { selectDestination($0) })) {
      Section {
        ForEach([AppDestination.work, .inbox, .transactions, .documents, .chat]) { destination in
          sidebarLink(destination)
        }
      }
      Section {
        sidebarLink(.sync)
        if !pinsSearchAndSettings {
          sidebarLink(.settings)
          sidebarLink(.search)
        }
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if pinsSearchAndSettings {
        VStack(spacing: 2) {
          sidebarFooterButton(.search)
          sidebarFooterButton(.settings)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(PrototypeTheme.raised)
      }
    }
    .navigationTitle("app.name")
    .toolbarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        sidebarCreateMenu
      }
    }
    .navigationSplitViewColumnWidth(
      min: dynamicTypeSize.isAccessibilitySize ? 250 : 160,
      ideal: dynamicTypeSize.isAccessibilitySize ? 280 : 190,
      max: dynamicTypeSize.isAccessibilitySize ? 320 : 230
    )
    .tint(PrototypeTheme.sidebarSelection)
    .scrollContentBackground(.hidden)
    .background(PrototypeTheme.raised)
  }

  var sidebarCreateMenu: some View {
    Menu {
      if let createTransaction {
        Button("dock.transaction", systemImage: "square.and.pencil") {
          PrototypeHaptics.impact()
          createTransaction()
        }
      }
      if let importTransaction {
        Button("dock.transaction.photo", systemImage: "photo") {
          PrototypeHaptics.impact()
          importTransaction()
        }
      }
      Button("dock.task.create", systemImage: "checkmark.circle") {
        PrototypeHaptics.impact()
        creatingTask = true
      }
      Button("document.create", systemImage: "doc.badge.plus") {
        PrototypeHaptics.impact()
        choosingDocumentLocation = true
      }
      Button("automation.create", systemImage: "bolt.badge.clock") {
        startingAutomation = true
        selectDestination(.chat)
      }
      .accessibilityIdentifier("dock.automation.create")
    } label: {
      PrototypeGlyph(symbol: "plus", weight: .bold)
        .frame(width: 16, height: 16)
        .accessibilityLabel(Text("dock.add"))
    }
    .accessibilityIdentifier("dock.add")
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
      case .sync:
        NavigationStack { SyncStatusView() }
      case .settings:
        NavigationStack { SettingsView() }
      }
    }
  }

  func workStack(wide: Bool, onSelect: ((String) -> Void)?) -> some View {
    NavigationStack(path: $workPath) {
      WorkView(
        onSelect: onSelect, selectedID: wide ? selectedWorkID : nil,
        draftCount: draftCount, onOpenDrafts: openDrafts
      )
      .navigationDestination(for: PrototypeRoute.self) { route in
        routeContent(route, wide: wide)
      }
    }
  }

  func inboxStack(wide: Bool, onSelect: ((String) -> Void)?) -> some View {
    NavigationStack(path: $inboxPath) {
      InboxView(
        onSelect: onSelect, selectedID: wide ? selectedInboxID : nil,
        draftEntries: draftEntries, onOpenDraft: openDraft
      )
      .navigationDestination(for: PrototypeRoute.self) { route in
        routeContent(route, wide: wide)
      }
    }
  }

  @ViewBuilder func searchDestination(wide: Bool) -> some View {
    #if DEBUG
      SearchView(
        query: $searchQuery, path: $searchPath, focus: $searchFocused,
        detail: { routeContent($0, wide: false) }, recorded: recordedTransactions,
        drafts: transactionDrafts, editorStore: draftStore,
        onChange: { draftsRevision += 1 }, onOpenDraft: openDraft)
    #else
      SearchView(query: $searchQuery, path: $searchPath, focus: $searchFocused) { route in
        routeContent(route, wide: false)
      }
    #endif
  }

  var transactionsDestination: some View {
    NavigationStack {
      #if DEBUG
        TransactionsView(
          recorded: recordedTransactions, drafts: transactionDrafts, editorStore: draftStore,
          onOpenDraft: openDraft, onChange: { draftsRevision += 1 })
      #else
        TransactionsView()
      #endif
    }
  }

  func sidebarLink(_ destination: AppDestination) -> some View {
    NavigationLink(value: destination) {
      if dynamicTypeSize.isAccessibilitySize {
        sidebarLabel(destination)
      } else {
        Label(destination.title, systemImage: destination.symbol)
          .listItemTint(PrototypeTheme.sidebarIcon)
      }
    }
    .accessibilityIdentifier(destination.accessibilityID)
  }

  func sidebarFooterButton(_ destination: AppDestination) -> some View {
    let selected = selection == destination
    return Button {
      selectDestination(destination)
    } label: {
      sidebarLabel(destination)
        .foregroundStyle(selected ? .white : .primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(
          selected ? PrototypeTheme.sidebarSelection : .clear, in: .rect(cornerRadius: 12)
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier(destination.accessibilityID)
  }

  @ViewBuilder func sidebarLabel(_ destination: AppDestination) -> some View {
    let icon = PrototypeGlyph(
      symbol: destination.symbol, weight: selection == destination ? .fill : .regular
    )
    .frame(width: 18, height: 18)
    .foregroundStyle(selection == destination ? .white : PrototypeTheme.sidebarIcon)
    .accessibilityHidden(true)
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 4) {
        icon
        Text(destination.title)
          .foregroundStyle(selection == destination ? .white : .primary)
          .fixedSize(horizontal: false, vertical: true)
      }
    } else {
      Label {
        Text(destination.title)
      } icon: {
        icon
      }
    }
  }

  func routeContent(_ route: PrototypeRoute, wide: Bool) -> some View {
    routeView(route, wide: wide)
      .toolbar {
        // A pushed destination replaces the parent toolbar in the two-column layout.
        if isRegularWidth && !wide {
          ToolbarItem(placement: .primaryAction) { chatButton }
        }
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
    case .document(let id): PersonalDocumentDetail(id: id)
    case .project(let id): ProjectDetail(id: id)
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
