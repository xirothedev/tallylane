import SwiftUI
import TallylanePrototype
import UIKit

struct AppShell: View {
  @Environment(LocalDiagnostics.self) var diagnostics
  @Environment(\.horizontalSizeClass) var horizontalSizeClass
  @Environment(\.dynamicTypeSize) var dynamicTypeSize
  @Environment(\.locale) var locale
  @Environment(\.scenePhase) var scenePhase
  @State var store = AppShell.makeStore()
  @Environment(SepayAccountModel.self) var server
  @State var selection: AppDestination? = .overview
  @State var detail: PrototypeDetail?
  @State var columns: NavigationSplitViewVisibility = .all
  @State var searchQuery = ""
  @State var searchPath: [PrototypeRoute] = []
  @State var searchReturnDestination: AppDestination = .overview
  @FocusState var searchFocused: Bool
  @State var overviewPath = NavigationPath()
  @State var transactionsPath: [PrototypeRoute] = []
  @State var workPath: [PrototypeRoute] = []
  @State var inboxPath: [PrototypeRoute] = []
  @State var mainChatPresented = false
  @State var creating = false
  @State var detailChat: DetailChatRoute?
  @State var pendingTriggerInbox: String?
  @State var previousSelection: AppDestination = .overview
  @State var chatReturnPaths: (work: [PrototypeRoute], inbox: [PrototypeRoute])?

  @State var manualEntryRequest: ManualEntryRequest?
  @State var creatingTask = false
  @State var choosingDocumentLocation = false
  @State var pendingDocument: DocumentEditorRequest?
  @State var creatingDocument: DocumentEditorRequest?
  @State var documentToOpen: UUID?
  @State var startingAutomation = false

  #if DEBUG
    @State var draftStore: SyntheticManualEntry.MemoryStore
    @State var draftsRevision = 0
    @AppStorage(ShortcutPhotoPilot.preferenceKey) var shortcutPhotoEnabled = false

    init(draftStore: SyntheticManualEntry.MemoryStore? = nil) {
      _draftStore = State(initialValue: draftStore ?? .forPrototype())
    }
  #endif

  var destination: AppDestination { selection ?? .overview }
  var isRegularWidth: Bool { horizontalSizeClass == .regular }

  /// Search takes the whole screen until a result is opened.
  var showsDock: Bool {
    !isRegularWidth && destination != .chat && !(destination == .search && searchPath.isEmpty)
  }

  /// The labelled destination that the current screen belongs to.
  var dockSelection: AppDestination {
    switch destination {
    case .settings: .overview
    case .documents: .work
    case .search: searchReturnDestination
    case .overview, .transactions, .inbox, .work, .chat: destination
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
          .accessibilityHidden(creating)
      }
      .overlay(alignment: .bottomTrailing) {
        if showsDock {
          ZStack(alignment: .bottomTrailing) {
            if creating {
              Color.black.opacity(0.08)
                .ignoresSafeArea()
                .onTapGesture { creating = false }
                .accessibilityHidden(true)
            }
            CompactDock(
              selection: dockSelection,
              availableWidth: geometry.size.width,
              creating: $creating,
              select: selectDestination,
              createTask: { creatingTask = true },
              createDocument: { choosingDocumentLocation = true },
              createTransaction: createTransaction,
              importTransaction: importTransaction,
              createAutomation: {
                startingAutomation = true
                mainChatPresented = true
              }
            )
          }
        }
      }
      .environment(\.usesCompactDock, showsDock)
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
      .sheet(
        isPresented: $mainChatPresented,
        onDismiss: { startingAutomation = false },
        content: {
          ChatPlaceholderView(
            context: .general, startAutomation: startingAutomation,
            onClose: { mainChatPresented = false }
          )
          .presentationDetents([.large])
          .presentationDragIndicator(.visible)
        }
      )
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
        },
        content: {
          DocumentPicker(mode: .location) { result in
            if case .location(let projectID) = result {
              pendingDocument = .init(projectID: projectID)
            }
          }
        }
      )
      .sheet(item: $creatingDocument) { request in
        DocumentEditor(request: request) { id in
          if isRegularWidth {
            selectDestination(.documents)
            documentToOpen = id
          } else {
            selectDestination(.work)
            workPath = [.documents, .document(id)]
          }
        }
      }
      .onChange(of: selection) { old, new in
        handleSelectionChange(from: old, to: new)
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
      .onChange(of: isRegularWidth) { _, _ in creating = false }
      .onChange(of: server.isConfigured, initial: true) { _, configured in
        // Built-in samples would only contradict real data.
        if configured, store.scenario == .samples { store.load(.empty) }
      }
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
        overviewPath = NavigationPath()
        transactionsPath = []
        workPath = []
        inboxPath = []
        searchPath = []
        searchQuery = ""
        chatReturnPaths = nil
        selectInitialDetail()
      }
      .environment(\.openMainTriggerInbox, { id in openTriggerInbox(id, wide: wide) })
    }
    .environment(store)
    .tint(PrototypeTheme.accent)
    .preferredColorScheme(colorScheme)
    .background(PrototypeTheme.canvas)
  }
}

struct ManualEntryRequest: Identifiable {
  let id = UUID()
  let draftID: UUID?
  let draftsOnly: Bool
  var fromPhoto = false
}
