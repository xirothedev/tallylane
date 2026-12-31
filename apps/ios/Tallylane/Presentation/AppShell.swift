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
  @State var selection: AppDestination? = .work
  @State var detail: PrototypeDetail? = .work("rent-draft")
  @State var columns: NavigationSplitViewVisibility = .all
  @State var searchQuery = ""
  @State var searchPath: [PrototypeRoute] = []
  @State var searchReturnDestination: AppDestination = .work
  @FocusState var searchFocused: Bool
  @State var workPath: [PrototypeRoute] = []
  @State var inboxPath: [PrototypeRoute] = []
  @State var mainChatPresented = false
  @State var dockPanel: DockPanel?
  @State var detailChat: DetailChatRoute?
  @State var pendingTriggerInbox: String?
  @State var previousSelection: AppDestination = .work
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

  var destination: AppDestination { selection ?? .work }
  var isRegularWidth: Bool { horizontalSizeClass == .regular }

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
          selectDestination(.documents)
          documentToOpen = id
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
      .onChange(of: isRegularWidth) { _, _ in dockPanel = nil }
      .task(id: scenePhase == .active) {
        // Another device may have changed the account since the app was last in front.
        guard scenePhase == .active else { return }
        await store.loadPersonalWork()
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
}

struct ManualEntryRequest: Identifiable {
  let id = UUID()
  let draftID: UUID?
  let draftsOnly: Bool
  var fromPhoto = false
}
