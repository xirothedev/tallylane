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

  var recordedTransactions: [ManualEntry.Record] {
    _ = draftsRevision
    return draftStore.records.sorted { $0.value.occurredAt > $1.value.occurredAt }
  }

  var transactionDrafts: [ManualEntry.DraftRecord] {
    _ = draftsRevision
    return draftStore.drafts
  }

  var draftCount: Int {
    _ = draftsRevision
    return draftStore.drafts.count
  }

  var draftEntries: [DraftInboxEntry] {
    _ = draftsRevision
    return draftStore.drafts.map { record in
      let amount = record.draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
      return DraftInboxEntry(
        id: record.id,
        summary: amount.isEmpty ? record.draft.currency : "\(amount) \(record.draft.currency)")
    }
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
    draftStore.unavailable
      ? nil
      : {
        manualEntryRequest = ManualEntryRequest(draftID: nil, draftsOnly: false)
      }
  }

  var importTransaction: (() -> Void)? {
    draftStore.unavailable
      ? nil
      : {
        manualEntryRequest = ManualEntryRequest(draftID: nil, draftsOnly: false, fromPhoto: true)
      }
  }

  @ViewBuilder func manualEntrySheet(_ request: ManualEntryRequest) -> some View {
    ManualEntryView(
      store: draftStore, draftID: request.draftID, draftsOnly: request.draftsOnly,
      fromPhoto: request.fromPhoto,
      onDraftsChanged: { draftsRevision += 1 },
      onTransactionSaved: { selectDestination(.transactions) },
      onFinish: { manualEntryRequest = nil }
    )
    .composerSheetPresentation()
  }

  func saveImageDraft(_ details: AgentPhotoReview.Details) async throws {
    guard details.review != .sensitive else { throw ManualEntry.StorageError.unavailable }
    var draft = ManualEntry.Draft(convention: .preferred)
    draft.suggestPhotoFields(
      details, source: locale.appString("entry.photo.source"), includeDate: true)
    _ = try await draftStore.writeDraft(draft, id: nil)
    draftsRevision += 1
  }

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
