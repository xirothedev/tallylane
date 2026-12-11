import SwiftUI
import TallylanePrototype
import UIKit

struct AppShell: View {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var store = AppShell.makeStore()
  @State private var selection: AppDestination? = .work
  @State private var detail: PrototypeDetail? = .work("rent-draft")
  @State private var columns: NavigationSplitViewVisibility = .all
  @State private var workPath: [PrototypeRoute] = []
  @State private var inboxPath: [PrototypeRoute] = []
  @State private var activeChat: ChatContext?
  @State private var automationChat: AutomationChatRoute?
  @State private var pendingTriggerInbox: String?
  @State private var previousSelection: AppDestination = .work
  @State private var chatReturnPaths: (work: [PrototypeRoute], inbox: [PrototypeRoute])?

  @State private var manualEntryRequest: ManualEntryRequest?

  #if DEBUG
    @State private var draftStore: SyntheticManualEntry.MemoryStore
    @State private var draftsRevision = 0

    init(draftStore: SyntheticManualEntry.MemoryStore = SyntheticManualEntry.MemoryStore()) {
      _draftStore = State(initialValue: draftStore)
    }
  #endif

  private var destination: AppDestination { selection ?? .work }
  private var isRegularWidth: Bool { horizontalSizeClass == .regular }

  @MainActor private static func makeStore() -> PrototypeStore {
    let arguments = ProcessInfo.processInfo.arguments
    #if DEBUG
      let prefix = "dev.xirothedev.tallylane.test.greeting."
      if let index = arguments.firstIndex(of: "-prototype-greeting-suite"),
        arguments.indices.contains(index + 1)
      {
        let suite = arguments[index + 1]
        if suite.hasPrefix(prefix), UUID(uuidString: String(suite.dropFirst(prefix.count))) != nil,
          let preferences = UserDefaults(suiteName: suite)
        {
          return PrototypeStore(
            arguments: arguments, preferences: preferences, preferencesDomain: suite)
        }
      }
    #endif
    return PrototypeStore(
      arguments: arguments, preferences: .standard,
      preferencesDomain: Bundle.main.bundleIdentifier)
  }

  var body: some View {
    GeometryReader { geometry in
      let wide =
        horizontalSizeClass == .regular && geometry.size.width >= 1_000
        && !dynamicTypeSize.isAccessibilitySize
      HStack(spacing: 0) {
        Group {
          if isRegularWidth && destination == .chat {
            NavigationSplitView(columnVisibility: $columns) {
              sidebar
            } detail: {
              ChatPlaceholderView(
                context: .general, onClose: { selectDestination(previousSelection) })
            }
          } else if wide {
            wideLayout
          } else if horizontalSizeClass == .regular {
            NavigationSplitView(columnVisibility: $columns) {
              sidebar
            } detail: {
              navigationContent(wide: false)
                .toolbar { ToolbarItem(placement: .primaryAction) { chatButton } }
            }
            .navigationSplitViewStyle(.balanced)
          } else {
            navigationContent(wide: false)
              .safeAreaInset(edge: .bottom, spacing: 0) { compactDock }
          }
        }
        if isRegularWidth, wide, let context = activeChat, context != .general {
          Divider()
          ChatPlaceholderView(context: context, focusOnOpen: true, onClose: { activeChat = nil })
            .frame(width: min(400, geometry.size.width * 0.36))
            .accessibilityIdentifier("chat.panel")
        } else if isRegularWidth, wide, let automationChat {
          Divider()
          ChatPlaceholderView(
            automationID: automationChat.id, focusOnOpen: true,
            onClose: { self.automationChat = nil }
          )
          .frame(width: min(400, geometry.size.width * 0.36))
          .accessibilityIdentifier("chat.panel")
        }
      }
      .environment(
        \.openContextChat,
        { context in
          automationChat = nil
          activeChat = context
        }
      )
      .environment(
        \.openAutomationChat,
        { id in
          activeChat = nil
          automationChat = AutomationChatRoute(id: id)
        }
      )
      .overlay(alignment: .top) {
        VStack(spacing: 4) {
          if activeChat == nil, automationChat == nil, destination != .chat {
            UrgentNoticeBanner()
          }
          FeedbackBanner()
        }
      }
      .sheet(
        item: Binding(
          get: { isRegularWidth && wide ? nil : activeChat },
          set: { activeChat = $0 }
        )
      ) { context in
        ChatPlaceholderView(context: context, onClose: { activeChat = nil })
          .presentationDetents([.large])
          .presentationDragIndicator(.visible)
      }
      .sheet(
        item: Binding(
          get: { isRegularWidth && wide ? nil : automationChat },
          set: { automationChat = $0 }
        )
      ) { route in
        ChatPlaceholderView(automationID: route.id, onClose: { automationChat = nil })
          .presentationDetents([.large])
          .presentationDragIndicator(.visible)
      }
      .sheet(item: $manualEntryRequest) { request in
        manualEntrySheet(request)
      }
      .onChange(of: selection) { old, new in
        if new == .chat {
          activeChat = nil
          automationChat = nil
        }
        if old != .chat, let old { previousSelection = old }
        if new == .inbox, let id = pendingTriggerInbox {
          detail = .inbox(id)
          pendingTriggerInbox = nil
        } else if new != .chat, old != .chat || new != previousSelection {
          // Leaving Chat for a different destination must not keep the pre-chat detail;
          // closing Chat still returns to the detail it was opened from.
          selectInitialDetail()
        }
      }
      .onChange(of: store.scenario) { _, _ in
        workPath = []
        inboxPath = []
        chatReturnPaths = nil
        selectInitialDetail()
      }
      .environment(
        \.openSecondaryDestination,
        { id in
          guard let next = AppDestination(rawValue: id) else { return }
          selectDestination(next)
        }
      )
      .environment(\.openMainTriggerInbox, { id in openTriggerInbox(id, wide: wide) })
    }
    .environment(store)
    .tint(PrototypeTheme.accent)
    .preferredColorScheme(colorScheme)
    .background(PrototypeTheme.canvas)
  }

  private var wideLayout: some View {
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
          case .work(let id): WorkDetailView(itemID: id)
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

  private var sidebar: some View {
    List(selection: Binding(get: { selection }, set: { selectDestination($0) })) {
      Section {
        ForEach(AppDestination.primary) { destination in
          sidebarLink(destination)
        }
      }
      Section {
        ForEach(AppDestination.secondary) { destination in
          sidebarLink(destination)
        }
      }
    }
    .navigationTitle("app.name")
    .navigationSplitViewColumnWidth(
      min: dynamicTypeSize.isAccessibilitySize ? 250 : 160,
      ideal: dynamicTypeSize.isAccessibilitySize ? 280 : 190,
      max: dynamicTypeSize.isAccessibilitySize ? 320 : 230
    )
    .tint(PrototypeTheme.sidebarSelection)
    .scrollContentBackground(.hidden)
    .background(PrototypeTheme.canvas)
  }

  @ViewBuilder private func navigationContent(wide: Bool) -> some View {
    let selectWork: ((String) -> Void)? = { id in
      if wide { detail = .work(id) } else { workPath.append(.work(id)) }
    }
    let selectInbox: ((String) -> Void)? = { id in
      if wide { detail = .inbox(id) } else { inboxPath.append(.inbox(id)) }
    }
    Group {
      switch destination {
      case .work:
        NavigationStack(path: $workPath) {
          WorkView(
            onSelect: selectWork, selectedID: wide ? selectedWorkID : nil,
            draftCount: draftCount, onOpenDrafts: openDrafts
          )
          .navigationDestination(for: PrototypeRoute.self) { route in
            routeContent(route, wide: wide)
          }
        }
      case .chat:
        ChatPlaceholderView(context: .general, onClose: { selectDestination(previousSelection) })
      case .inbox:
        NavigationStack(path: $inboxPath) {
          InboxView(
            onSelect: selectInbox, selectedID: wide ? selectedInboxID : nil,
            draftEntries: draftEntries, onOpenDraft: openDraft
          )
          .navigationDestination(for: PrototypeRoute.self) { route in
            routeContent(route, wide: wide)
          }
        }
      case .search:
        NavigationStack {
          SearchView(onSelectWork: selectWork, onSelectInbox: selectInbox)
        }
      case .transactions:
        NavigationStack { TransactionsView() }
      case .sync:
        NavigationStack { SyncStatusView() }
      case .settings:
        NavigationStack { SettingsView() }
      }
    }
  }

  private func sidebarLink(_ destination: AppDestination) -> some View {
    NavigationLink(value: destination) {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 4) {
          Image(systemName: destination.symbol)
            .foregroundStyle(selection == destination ? .white : PrototypeTheme.sidebarIcon)
            .accessibilityHidden(true)
          Text(destination.title)
            .foregroundStyle(selection == destination ? .white : .primary)
            .fixedSize(horizontal: false, vertical: true)
        }
      } else {
        Label(destination.title, systemImage: destination.symbol)
          .listItemTint(PrototypeTheme.sidebarIcon)
      }
    }
    .accessibilityIdentifier(destination.accessibilityID)
  }

  @ViewBuilder private func routeContent(_ route: PrototypeRoute, wide: Bool) -> some View {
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
    }
  }

  private var compactDock: some View {
    HStack(spacing: 10) {
      HStack(spacing: 4) {
        dockButton(.work)
        dockButton(.inbox)
        Button {
          if isRegularWidth { selectDestination(.chat) } else { activeChat = .general }
        } label: {
          Image(systemName: AppDestination.chat.symbol).font(.title3)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: 56, height: 48)
            .contentShape(Capsule())
        }
        .accessibilityLabel(Text("navigation.chat"))
        .accessibilityIdentifier("chat.open")
      }
      .padding(6)
      .modifier(DockSurface())
      dockButton(.search)
        .frame(width: 60, height: 60)
        .modifier(DockSurface())
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 8)
  }

  private func dockButton(_ item: AppDestination) -> some View {
    Button {
      selection = item
    } label: {
      Image(systemName: item.symbol).font(.title3)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: 56, height: 48)
        .background(
          destination == item ? PrototypeTheme.accent.opacity(0.13) : .clear,
          in: Capsule()
        )
        .contentShape(Capsule())
    }
    .accessibilityLabel(Text(item.title))
    .tint(destination == item ? PrototypeTheme.accent : .primary)
    .accessibilityAddTraits(destination == item ? .isSelected : [])
    .accessibilityIdentifier(item.accessibilityID)
  }

  private var chatButton: some View {
    ChatToolbarButton {
      if isRegularWidth { selectDestination(.chat) } else { activeChat = .general }
    }
  }

  private var colorScheme: ColorScheme? {
    switch store.appearance {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }

  private var selectedWorkID: String? {
    if case .work(let id) = detail { id } else { nil }
  }

  private var selectedInboxID: String? {
    if case .inbox(let id) = detail { id } else { nil }
  }

  private func selectInitialDetail() {
    switch destination {
    case .work: detail = store.visibleWork.first.map { .work($0.id) }
    case .inbox: detail = store.inbox.first.map { .inbox($0.id) }
    case .search, .transactions, .sync, .settings: detail = nil
    case .chat: break
    }
  }

  private var draftCount: Int {
    #if DEBUG
      _ = draftsRevision
      return draftStore.drafts.count
    #else
      return 0
    #endif
  }

  private var draftEntries: [DraftInboxEntry] {
    #if DEBUG
      _ = draftsRevision
      return draftStore.drafts.map { record in
        let amount = record.draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        return DraftInboxEntry(
          id: record.id,
          summary: amount.isEmpty ? record.draft.currency : "\(amount) \(record.draft.currency)")
      }
    #else
      return []
    #endif
  }

  private func openDrafts() {
    manualEntryRequest = ManualEntryRequest(draftID: nil, draftsOnly: true)
  }

  private func openTriggerInbox(_ triggerID: String, wide: Bool) {
    guard !store.chatCompositionActive else {
      store.notifyChatCompositionBlocksNavigation()
      return
    }
    guard let item = store.inboxForMainTrigger(id: triggerID) else { return }
    store.acknowledgeUrgentNotice(id: triggerID)
    activeChat = nil
    automationChat = nil
    if selection != .inbox { pendingTriggerInbox = item.id }
    selectDestination(.inbox)
    if wide { detail = .inbox(item.id) } else { inboxPath = [.inbox(item.id)] }
  }

  private func openDraft(_ id: UUID) {
    manualEntryRequest = ManualEntryRequest(draftID: id, draftsOnly: false)
  }

  @ViewBuilder private func manualEntrySheet(_ request: ManualEntryRequest) -> some View {
    #if DEBUG
      SyntheticManualEntryView(
        store: draftStore, draftID: request.draftID, draftsOnly: request.draftsOnly,
        onDraftsChanged: { draftsRevision += 1 },
        onFinish: { manualEntryRequest = nil })
    #else
      EmptyView()
    #endif
  }

  private func selectDestination(_ next: AppDestination?) {
    if next != selection && store.chatCompositionActive {
      store.notifyChatCompositionBlocksNavigation()
      return
    }
    if next == .chat && destination != .chat {
      chatReturnPaths = (workPath, inboxPath)
    } else if destination == .chat && next != .chat, let paths = chatReturnPaths {
      workPath = paths.work
      inboxPath = paths.inbox
      chatReturnPaths = nil
    }
    selection = next
  }
}

private struct ChatToolbarButton: View {
  @Environment(\.colorScheme) private var colorScheme
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "bubble.left.and.bubble.right")
        .font(.title3)
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.glass)
    .tint(colorScheme == .dark ? .white : .black)
    .accessibilityLabel(Text("navigation.chat"))
    .accessibilityIdentifier("chat.open")
    .id(colorScheme)
  }
}

private enum AppDestination: String, CaseIterable, Identifiable {
  case work, inbox, chat, search, transactions, sync, settings
  static let primary: [AppDestination] = [.work, .inbox, .chat, .search]
  static let secondary: [AppDestination] = [.transactions, .sync, .settings]
  var id: Self { self }
  var title: LocalizedStringKey {
    switch self {
    case .work: "navigation.work"
    case .inbox: "navigation.inbox"
    case .chat: "navigation.chat"
    case .search: "navigation.search"
    case .transactions: "navigation.transactions"
    case .sync: "navigation.sync"
    case .settings: "navigation.settings"
    }
  }
  var symbol: String {
    switch self {
    case .work: "list.bullet"
    case .inbox: "tray"
    case .chat: "bubble.left.and.bubble.right"
    case .search: "magnifyingglass"
    case .transactions: "list.bullet"
    case .sync: "arrow.triangle.2.circlepath"
    case .settings: "gearshape"
    }
  }
  var accessibilityID: String { "navigation.\(rawValue)" }
}

/// A saved transaction draft shown in Inbox; one entry per saved draft.
struct DraftInboxEntry: Identifiable {
  let id: UUID
  let summary: String
}

private struct ManualEntryRequest: Identifiable {
  let id = UUID()
  let draftID: UUID?
  let draftsOnly: Bool
}

private struct OpenContextChatKey: EnvironmentKey {
  static let defaultValue: (ChatContext) -> Void = { _ in }
}

private struct AutomationChatRoute: Identifiable {
  let id: String
}

private struct OpenAutomationChatKey: EnvironmentKey {
  static let defaultValue: (String) -> Void = { _ in }
}

private struct OpenMainTriggerInboxKey: EnvironmentKey {
  static let defaultValue: (String) -> Void = { _ in }
}

extension EnvironmentValues {
  var openContextChat: (ChatContext) -> Void {
    get { self[OpenContextChatKey.self] }
    set { self[OpenContextChatKey.self] = newValue }
  }
  var openAutomationChat: (String) -> Void {
    get { self[OpenAutomationChatKey.self] }
    set { self[OpenAutomationChatKey.self] = newValue }
  }
  var openMainTriggerInbox: (String) -> Void {
    get { self[OpenMainTriggerInboxKey.self] }
    set { self[OpenMainTriggerInboxKey.self] = newValue }
  }
}
