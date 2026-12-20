import SwiftUI
import TallylanePrototype
import UIKit

struct AppShell: View {
  @Environment(LocalDiagnostics.self) private var diagnostics
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.locale) private var locale
  @Environment(\.scenePhase) private var scenePhase
  @State private var store = AppShell.makeStore()
  @State private var selection: AppDestination? = .work
  @State private var detail: PrototypeDetail? = .work("rent-draft")
  @State private var columns: NavigationSplitViewVisibility = .all
  @State private var searchQuery = ""
  @State private var searchPath: [PrototypeRoute] = []
  @State private var searchReturnDestination: AppDestination = .work
  @FocusState private var searchFocused: Bool
  @State private var workPath: [PrototypeRoute] = []
  @State private var inboxPath: [PrototypeRoute] = []
  @State private var mainChatPresented = false
  @State private var dockPanel: DockPanel?
  @State private var detailChat: DetailChatRoute?
  @State private var pendingTriggerInbox: String?
  @State private var previousSelection: AppDestination = .work
  @State private var chatReturnPaths: (work: [PrototypeRoute], inbox: [PrototypeRoute])?

  @State private var manualEntryRequest: ManualEntryRequest?
  @State private var creatingTask = false
  @State private var choosingDocumentLocation = false
  @State private var pendingDocument: DocumentEditorRequest?
  @State private var creatingDocument: DocumentEditorRequest?
  @State private var documentToOpen: UUID?
  @State private var startingAutomation = false

  #if DEBUG
    @State private var draftStore: SyntheticManualEntry.MemoryStore
    @State private var draftsRevision = 0
    @AppStorage(ShortcutPhotoPilot.preferenceKey) private var shortcutPhotoEnabled = false

    init(draftStore: SyntheticManualEntry.MemoryStore? = nil) {
      _draftStore = State(initialValue: draftStore ?? .forPrototype())
    }
  #endif

  private var destination: AppDestination { selection ?? .work }
  private var isRegularWidth: Bool { horizontalSizeClass == .regular }

  @MainActor private static func makeStore() -> PrototypeStore {
    #if DEBUG
      let arguments = ProcessInfo.processInfo.arguments
      if arguments.contains("-prototype-personal-work-unavailable") {
        return PrototypeStore(
          arguments: arguments, personalPersistence: UnavailablePersonalWorkDatabase())
      }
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
      var persistence: (any PersonalWorkPersistence)?
      if let flag = arguments.firstIndex(of: "-personal-work-test-store"),
        arguments.indices.contains(flag + 1), let id = UUID(uuidString: arguments[flag + 1])
      {
        persistence = openPersonalWork(testID: id)
      } else if !arguments.contains(where: {
        $0.hasPrefix("-prototype-") || $0.hasPrefix("-debug-")
      }) {
        persistence = openPersonalWork()
      }
      return PrototypeStore(
        arguments: arguments, preferences: .standard,
        preferencesDomain: Bundle.main.bundleIdentifier, personalPersistence: persistence)
    #else
      return PrototypeStore(
        preferences: .standard, preferencesDomain: Bundle.main.bundleIdentifier,
        personalPersistence: openPersonalWork())
    #endif
  }

  private static func openPersonalWork(testID: UUID? = nil) -> any PersonalWorkPersistence {
    do { return try PersonalWorkDatabase.forApp(testID: testID) } catch {
      return UnavailablePersonalWorkDatabase()
    }
  }

  var body: some View {
    GeometryReader { geometry in
      let wide =
        horizontalSizeClass == .regular && geometry.size.width >= 1_000
        && !dynamicTypeSize.isAccessibilitySize
      VStack(spacing: 0) {
        #if !DEBUG
          Text("release.synthetic")
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .accessibilityIdentifier("release.synthetic")
        #endif
        if !mainChatPresented, detailChat == nil, destination != .chat {
          UrgentNoticeBanner()
        }
        navigationLayout(wide: wide, width: geometry.size.width)
          .accessibilityHidden(dockPanel != nil)
      }
      .overlay(alignment: .bottomTrailing) {
        if (!isRegularWidth && destination != .chat) || mainChatPresented {
          ZStack(alignment: .bottomTrailing) {
            if dockPanel != nil {
              Color.black.opacity(0.08)
                .ignoresSafeArea()
                .onTapGesture { dockPanel = nil }
                .accessibilityHidden(true)
            }
            CompactDock(
              selection: destination,
              availableWidth: geometry.size.width,
              chatPresented: $mainChatPresented,
              panel: $dockPanel,
              searchQuery: $searchQuery,
              searchFocus: $searchFocused,
              searchActive: destination == .search && searchPath.isEmpty,
              closeSearch: { selectDestination(searchReturnDestination) },
              select: selectDestination,
              createTask: { creatingTask = true },
              createDocument: { choosingDocumentLocation = true },
              createTransaction: createTransaction,
              importTransaction: importTransaction,
              createAutomation: {
                startingAutomation = true
                mainChatPresented = true
              },
              startingAutomation: $startingAutomation
            )
          }
        }
      }
      .environment(\.usesCompactDock, !isRegularWidth && destination != .chat)
      .environment(\.detailChat, $detailChat)
      #if DEBUG
        .environment(\.saveAgentImageDraft, saveImageDraft)
      #endif
      .overlay(alignment: .top) { FeedbackBanner().allowsHitTesting(false) }
      .sheet(
        item: Binding(
          get: { isRegularWidth && !wide ? detailChat : nil },
          set: { detailChat = $0 }
        )
      ) { route in
        route.chatView()
          .presentationDetents([.large])
          .presentationDragIndicator(.visible)
      }
      .sheet(item: $manualEntryRequest) { request in
        manualEntrySheet(request)
      }
      .sheet(isPresented: $creatingTask) {
        TaskEditor(locale: locale) { fields in
          guard store.createTask(fields) != nil else { return false }
          workPath = []
          selectDestination(.work)
          if wide { selectInitialDetail() }
          return true
        }
      }
      .fullScreenCover(
        isPresented: $choosingDocumentLocation,
        onDismiss: {
          creatingDocument = pendingDocument
          pendingDocument = nil
        }
      ) {
        DocumentPicker(mode: .location) { result in
          if case .location(let projectID) = result {
            pendingDocument = .init(projectID: projectID)
          }
        }
      }
      .sheet(item: $creatingDocument) { request in
        DocumentEditor(request: request) { id in
          selectDestination(.documents)
          documentToOpen = id
        }
      }
      .onChange(of: selection) { old, new in
        dockPanel = nil
        if new == .chat {
          mainChatPresented = false
          detailChat = nil
        } else if old == .chat {
          startingAutomation = false
        }
        if old != .chat, let old { previousSelection = old }
        if new != .search { searchFocused = false }
        if new != .search && new != .chat {
          searchQuery = ""
          searchPath = []
        }
        if new == .inbox, let id = pendingTriggerInbox {
          detail = .inbox(id)
          pendingTriggerInbox = nil
        } else if new != .chat, old != .chat || new != previousSelection {
          // Leaving Chat for a different destination must not keep the pre-chat detail;
          // closing Chat still returns to the detail it was opened from.
          selectInitialDetail()
        }
      }
      .onChange(of: destination, initial: true) { _, destination in
        diagnostics.record(.destinationShown(destination))
      }
      .onChange(of: mainChatPresented) { _, presented in
        if presented { diagnostics.record(.agentOpened) }
      }
      .onChange(of: scenePhase, initial: true) { _, phase in
        guard phase == .active else { return }
        diagnostics.record(.appActive)
        #if DEBUG
          openShortcutPhotoDraft()
        #endif
      }
      #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: IngestPhotoIntent.didSave)) { _ in
          openShortcutPhotoDraft()
        }
        .onChange(of: shortcutPhotoEnabled) {
          draftStore = .forPrototype()
          draftsRevision += 1
          openShortcutPhotoDraft()
        }
      #endif
      .onChange(of: isRegularWidth) { _, _ in dockPanel = nil }
      .task(id: scenePhase == .active ? locale.identifier : nil) {
        guard scenePhase == .active else { return }
        let language = locale
        let available = await Task.detached(priority: .utility) {
          AutomationIntake.isAvailable(in: language)
        }.value
        guard !Task.isCancelled else { return }
        diagnostics.record(available ? .automationModelAvailable : .automationModelUnavailable)
      }
      .onChange(of: store.scenario) { _, _ in
        workPath = []
        inboxPath = []
        searchPath = []
        searchQuery = ""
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

  private func navigationLayout(wide: Bool, width: CGFloat) -> some View {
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

  private var sidebar: some View {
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
      case .transactions:
        NavigationStack {
          #if DEBUG
            TransactionsView(
              recorded: recordedTransactions, drafts: transactionDrafts, editorStore: draftStore,
              onOpenDraft: openDraft, onChange: { draftsRevision += 1 })
          #else
            TransactionsView()
          #endif
        }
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

  private func sidebarLink(_ destination: AppDestination) -> some View {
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

  private func sidebarFooterButton(_ destination: AppDestination) -> some View {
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

  @ViewBuilder private func sidebarLabel(_ destination: AppDestination) -> some View {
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

  private func routeContent(_ route: PrototypeRoute, wide: Bool) -> some View {
    routeView(route, wide: wide)
      .toolbar {
        // A pushed destination replaces the parent toolbar in the two-column layout.
        if isRegularWidth && !wide {
          ToolbarItem(placement: .primaryAction) { chatButton }
        }
      }
  }

  @ViewBuilder private func routeView(_ route: PrototypeRoute, wide: Bool) -> some View {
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

  private var chatButton: some View {
    ChatToolbarButton {
      selectDestination(.chat)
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
    case .inbox:
      detail = store.orderedInbox.first { $0.outcome != .dismissed }.map { .inbox($0.id) }
    case .search, .transactions, .documents, .sync, .settings: detail = nil
    case .chat: break
    }
  }

  #if DEBUG
    private func openShortcutPhotoDraft() {
      guard scenePhase == .active, draftStore.isDurable else { return }
      do {
        try draftStore.refreshFromRepository()
        draftsRevision += 1
        guard manualEntryRequest == nil, !mainChatPresented, detailChat == nil,
          !creatingTask, creatingDocument == nil, !choosingDocumentLocation,
          !startingAutomation,
          let draft = try draftStore.takeShortcutReview()
        else { return }
        dockPanel = nil
        manualEntryRequest = ManualEntryRequest(draftID: draft.id, draftsOnly: false)
      } catch {
        // Leave the committed draft in storage. The next launch can reopen it.
      }
    }

    private var recordedTransactions: [SyntheticManualEntry.Record] {
      _ = draftsRevision
      return draftStore.records.sorted { $0.value.occurredAt > $1.value.occurredAt }
    }

    private var transactionDrafts: [SyntheticManualEntry.DraftRecord] {
      _ = draftsRevision
      return draftStore.drafts
    }
  #endif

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
    mainChatPresented = false
    detailChat = nil
    if selection != .inbox { pendingTriggerInbox = item.id }
    selectDestination(.inbox)
    if wide { detail = .inbox(item.id) } else { inboxPath = [.inbox(item.id)] }
  }

  private func openDraft(_ id: UUID) {
    manualEntryRequest = ManualEntryRequest(draftID: id, draftsOnly: false)
  }

  private var createTransaction: (() -> Void)? {
    #if DEBUG
      draftStore.unavailable
        ? nil
        : {
          manualEntryRequest = ManualEntryRequest(draftID: nil, draftsOnly: false)
        }
    #else
      nil
    #endif
  }

  private var importTransaction: (() -> Void)? {
    #if DEBUG
      draftStore.unavailable
        ? nil
        : {
          manualEntryRequest = ManualEntryRequest(draftID: nil, draftsOnly: false, fromPhoto: true)
        }
    #else
      nil
    #endif
  }

  @ViewBuilder private func manualEntrySheet(_ request: ManualEntryRequest) -> some View {
    #if DEBUG
      SyntheticManualEntryView(
        store: draftStore, draftID: request.draftID, draftsOnly: request.draftsOnly,
        fromPhoto: request.fromPhoto,
        onDraftsChanged: { draftsRevision += 1 },
        onTransactionSaved: { selectDestination(.transactions) },
        onFinish: { manualEntryRequest = nil }
      )
      .composerSheetPresentation()
    #else
      EmptyView()
    #endif
  }

  #if DEBUG
    private func saveImageDraft(_ details: AgentPhotoReview.Details) -> Bool {
      guard details.review != .sensitive else { return false }
      var draft = SyntheticManualEntry.Draft(convention: .preferred)
      draft.suggestPhotoFields(
        details, source: locale.appString("entry.photo.source"), includeDate: true)
      do {
        _ = try draftStore.writeDraft(draft, id: nil)
        draftsRevision += 1
        return true
      } catch {
        return false
      }
    }
  #endif

  private func selectDestination(_ next: AppDestination?) {
    if next != selection && store.chatCompositionActive {
      store.notifyChatCompositionBlocksNavigation()
      PrototypeHaptics.warning()
      return
    }
    if next != selection { PrototypeHaptics.selection() }
    if next == .search {
      if destination == .search {
        searchPath = []
        searchFocused = true
      } else if destination != .chat {
        searchReturnDestination = destination
      }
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

enum AppDestination: String, CaseIterable, Identifiable {
  case work, inbox, chat, search, transactions, documents, sync, settings
  var id: Self { self }
  var title: LocalizedStringKey {
    switch self {
    case .work: "navigation.work"
    case .inbox: "navigation.inbox"
    case .chat: "navigation.chat"
    case .search: "navigation.search"
    case .transactions: "navigation.transactions"
    case .documents: "navigation.documents"
    case .sync: "navigation.sync"
    case .settings: "navigation.settings"
    }
  }
  var symbol: String {
    switch self {
    case .work: "checklist"
    case .inbox: "tray"
    case .chat: "ellipsis.bubble"
    case .search: "magnifyingglass"
    case .transactions: "list.bullet.rectangle"
    case .documents: "doc.on.doc"
    case .sync: "arrow.trianglehead.clockwise"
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
  var fromPhoto = false
}

private struct OpenMainTriggerInboxKey: EnvironmentKey {
  static let defaultValue: (String) -> Void = { _ in }
}

extension EnvironmentValues {
  var openMainTriggerInbox: (String) -> Void {
    get { self[OpenMainTriggerInboxKey.self] }
    set { self[OpenMainTriggerInboxKey.self] = newValue }
  }
}
