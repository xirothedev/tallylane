import SwiftUI
import TallylanePrototype

extension AppShell {
  func selectInitialDetail() {
    switch destination {
    case .work: detail = store.visibleWork.first.map { .work($0.id) }
    case .inbox:
      detail = store.pendingInbox.first.map { .inbox($0.id) }
    case .overview, .search, .transactions, .documents, .settings: detail = nil
    case .chat: break
    }
  }

  #if DEBUG
    func openShortcutPhotoDraft() {
      guard scenePhase == .active, draftStore.isDurable else { return }
      do {
        try draftStore.refreshFromRepository()
        draftsRevision += 1
        guard manualEntryRequest == nil, !mainChatPresented, detailChat == nil,
          !creatingTask, creatingDocument == nil, !choosingDocumentLocation,
          !startingAutomation,
          let draft = try draftStore.takeShortcutReview()
        else { return }
        creating = false
        manualEntryRequest = ManualEntryRequest(draftID: draft.id, draftsOnly: false)
      } catch {
        // Leave the committed draft in storage. The next launch can reopen it.
      }
    }

    var recordedTransactions: [SyntheticManualEntry.Record] {
      _ = draftsRevision
      return draftStore.records.sorted { $0.value.occurredAt > $1.value.occurredAt }
    }

    var transactionDrafts: [SyntheticManualEntry.DraftRecord] {
      _ = draftsRevision
      return draftStore.drafts
    }
  #endif

  var draftCount: Int {
    #if DEBUG
      _ = draftsRevision
      return draftStore.drafts.count
    #else
      return 0
    #endif
  }

  var draftEntries: [DraftInboxEntry] {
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

  func openDrafts() {
    manualEntryRequest = ManualEntryRequest(draftID: nil, draftsOnly: true)
  }

  func openTriggerInbox(_ triggerID: String, wide: Bool) {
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

  func openDraft(_ id: UUID) {
    manualEntryRequest = ManualEntryRequest(draftID: id, draftsOnly: false)
  }

  var createTransaction: (() -> Void)? {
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

  var importTransaction: (() -> Void)? {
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

  @ViewBuilder func manualEntrySheet(_ request: ManualEntryRequest) -> some View {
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
    func saveImageDraft(_ details: AgentPhotoReview.Details) -> Bool {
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

  func selectDestination(_ next: AppDestination?) {
    if next != selection && store.chatCompositionActive {
      store.notifyChatCompositionBlocksNavigation()
      PrototypeHaptics.warning()
      return
    }
    if next != selection { PrototypeHaptics.selection() }
    if next == selection, !isRegularWidth, let next { popToRoot(next) }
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

  /// Tapping the current destination again returns to its first page.
  private func popToRoot(_ destination: AppDestination) {
    switch destination {
    case .overview: overviewPath = NavigationPath()
    case .transactions: transactionsPath = []
    case .inbox: inboxPath = []
    case .work: workPath = []
    case .documents, .chat, .search, .settings: break
    }
  }
}
