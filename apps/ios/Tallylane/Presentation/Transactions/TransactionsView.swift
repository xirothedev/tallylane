import SwiftUI
import TallylanePrototype

struct TransactionsView: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.locale) private var locale
  @Environment(SepayAccountModel.self) private var server
  @State private var selectedServerTransaction: SepayTransaction?
  #if DEBUG
    var recorded: [SyntheticManualEntry.Record] = []
    var drafts: [SyntheticManualEntry.DraftRecord] = []
    var ledgerUnavailable = false
    var onOpenDraft: ((UUID) -> Void)?
  #endif

  var body: some View {
    List {
      #if DEBUG
        if ledgerUnavailable {
          CompactRow(symbol: "exclamationmark.triangle", symbolColor: PrototypeTheme.warning) {
            Text("ledger.unavailable").font(.subheadline)
          }
          .modifier(CollectionRowStyle())
        }
        if !drafts.isEmpty, let onOpenDraft {
          Section {
            ForEach(drafts) { entry in
              Button {
                onOpenDraft(entry.id)
              } label: {
                CompactRow(
                  symbol: "doc.badge.clock", symbolColor: PrototypeTheme.accent,
                  showsDisclosure: true
                ) {
                  VStack(alignment: .leading, spacing: Metrics.gapTight) {
                    Text("entry.drafts.inbox.item").font(.subheadline.weight(.semibold))
                    Text(
                      verbatim: entry.draft.note.isEmpty ? entry.draft.amountText : entry.draft.note
                    )
                    .font(.footnote).foregroundStyle(PrototypeTheme.secondaryText)
                    .modifier(CompactRowText())
                  }
                }
              }
              .buttonStyle(.plain)
              .modifier(CollectionRowStyle())
              .accessibilityIdentifier("transactions.draft.\(entry.id)")
            }
          } header: {
            CollectionSectionTitle(title: "entry.drafts.inbox.title")
          }
        }
        if !recorded.isEmpty {
          Section {
            ForEach(recorded) { record in
              NavigationLink(value: PrototypeRoute.recordedTransaction(record.id)) {
                RecordedTransactionRow(record: record, showsDisclosure: true)
              }
              .modifier(CollectionRowStyle())
              .accessibilityIdentifier("transactions.recorded.\(record.id)")
            }
          } header: {
            CollectionSectionTitle(title: "transactions.recorded")
          }
        }
      #endif
      if showsServerSection { serverSections }
      if showsEmptyState {
        ContentUnavailableView(
          "transactions.empty", systemImage: "list.bullet.rectangle",
          description: Text("transactions.empty.description")
        )
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .accessibilityIdentifier("transactions.empty")
      }
      ForEach(store.sources) { source in
        NavigationLink(value: PrototypeRoute.source(source.id)) {
          TransactionRow(
            title: Text(LocalizedStringKey(source.titleKey)),
            date: Text(source.date, format: .dateTime.day().month(.abbreviated)),
            amount: Text(
              -source.amountVND, format: .currency(code: "VND").precision(.fractionLength(0))),
            showsDisclosure: true)
        }
        .modifier(CollectionRowStyle())
        .accessibilityIdentifier("transactions.row.\(source.id)")
      }
    }
    .environment(\.timeZone, TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt)
    .feedListStyle()
    .accessibilityIdentifier("transactions.content")
    .modifier(MainPageStyle(title: "navigation.transactions"))
    .task { await server.refreshIfNeeded() }
    .refreshable { await server.refresh() }
    .sheet(item: $selectedServerTransaction) { transaction in
      ServerTransactionDetailSheet(transaction: transaction, model: server)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
  }

  private struct ServerTransactionGroup: Identifiable {
    let source: String
    let items: [SepayTransaction]
    var id: String { source }
  }

  private var serverGroups: [ServerTransactionGroup] {
    Dictionary(grouping: server.newestFirst, by: \.sourceLabel)
      .map { ServerTransactionGroup(source: $0.key, items: $0.value) }
      .sorted { $0.source.localizedCaseInsensitiveCompare($1.source) == .orderedAscending }
  }

  /// Without a server there is nothing to report unless a cached copy is left to show.
  private var showsServerSection: Bool {
    server.isConfigured || !server.transactions.isEmpty
  }

  private var showsEmptyState: Bool {
    #if DEBUG
      if !drafts.isEmpty || !recorded.isEmpty { return false }
    #endif
    return !showsServerSection && store.sources.isEmpty
  }

  @ViewBuilder private var serverSections: some View {
    Section {
      if server.isLoading && server.transactions.isEmpty {
        ServerLoadingRow()
          .frame(minHeight: Metrics.rowMin)
          .modifier(CollectionRowStyle())
      } else if server.transactions.isEmpty && server.lastError == nil {
        Text("transactions.server.empty")
          .font(.subheadline)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .frame(minHeight: Metrics.rowMin)
          .modifier(CollectionRowStyle())
      }
      if let lastError = server.lastError, lastError != .notConfigured {
        ServerErrorBanner(title: LocalizedStringKey(lastError.messageKey))
          .frame(minHeight: Metrics.rowMin)
          .modifier(CollectionRowStyle())
        if server.isConfigured {
          Button("transactions.server.retry") {
            Task {
              await server.refresh()
              if server.lastError == nil {
                ServerActionFeedback.success(locale.appString("transactions.server.refreshed"))
              } else if server.lastError != .notConfigured {
                ServerActionFeedback.failure()
              }
            }
          }
          .frame(minHeight: Metrics.rowMin)
          .disabled(server.isLoading)
          .modifier(CollectionRowStyle())
          .accessibilityIdentifier("transactions.server.retry")
        }
      }
      if !server.pendingReview.isEmpty {
        NavigationLink(value: PrototypeRoute.transactionReview) {
          PendingReviewRow(count: server.pendingReview.count)
        }
        .modifier(CollectionRowStyle())
        .accessibilityIdentifier("transactions.review")
      }
      if server.isShowingStaleCache
        || (!server.isConfigured && !server.transactions.isEmpty)
      {
        ServerCachedBanner(title: "transactions.server.cached")
          .frame(minHeight: Metrics.rowMin)
          .modifier(CollectionRowStyle())
          .accessibilityIdentifier("transactions.server.cached")
      }
    } header: {
      CollectionSectionTitle(title: "transactions.server")
    }

    ForEach(serverGroups) { group in
      Section {
        ForEach(group.items) { transaction in
          Button {
            selectedServerTransaction = transaction
          } label: {
            TransactionRow(
              title: Text(verbatim: transaction.displayTitle),
              date: Text(verbatim: transaction.rowDate(locale: locale)),
              amount: Text(verbatim: transaction.displayAmount(locale: locale)),
              inflow: transaction.direction.map { $0 == .incoming },
              showsDisclosure: true,
              possibleDuplicate: transaction.possibleDuplicate,
              status: transaction.decision?.titleKey
                ?? (transaction.needsReview ? "review.unconfirmed" : nil))
          }
          .buttonStyle(.plain)
          .modifier(CollectionRowStyle())
          .accessibilityIdentifier("transactions.server.\(transaction.id)")
        }
      } header: {
        CollectionSectionTitle(title: LocalizedStringKey(group.source))
      }
    }

    if server.nextCursor != nil {
      Section {
        Button("transactions.server.loadMore") {
          Task {
            await server.loadMoreTransactions()
            if server.lastError == nil {
              ServerActionFeedback.selection(
                locale.appString("transactions.server.loadedMore"))
            } else if server.lastError != .notConfigured {
              ServerActionFeedback.failure()
            }
          }
        }
        .frame(minHeight: Metrics.rowMin)
        .disabled(server.isLoading)
        .modifier(CollectionRowStyle())
        .accessibilityIdentifier("transactions.server.loadMore")
      }
    }
  }
}

/// The one entry point to unconfirmed synced transactions, shared by Transactions and Inbox.
struct PendingReviewRow: View {
  let count: Int

  var body: some View {
    CompactRow(
      symbol: "questionmark.circle", symbolColor: PrototypeTheme.accent, showsDisclosure: true
    ) {
      Text("review.pending \(count)")
        .font(.subheadline.weight(.semibold))
        .modifier(CompactRowText(lines: 2))
    }
  }
}

#if DEBUG
  private struct RecordedTransactionRow: View {
    let record: SyntheticManualEntry.Record
    var showsDisclosure = false
    @Environment(\.locale) private var locale

    var body: some View {
      TransactionRow(
        title: Text(verbatim: record.displayTitle(locale: locale)),
        date: Text(verbatim: record.draft.dateText(locale: locale)),
        amount: Text(verbatim: record.signedAmount(locale: locale)),
        inflow: record.value.direction == .inflow,
        showsDisclosure: showsDisclosure)
    }
  }

  extension SyntheticManualEntry.Record {
    func displayTitle(locale: Locale) -> String {
      if !draft.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return draft.note }
      return locale.appString(
        String.LocalizationValue("entry.direction." + draft.direction.rawValue))
    }

    func signedAmount(locale: Locale) -> String {
      MinorUnitText.signed(
        minorUnits: value.minorUnits, inflow: value.direction == .inflow,
        currencyCode: value.currencyCode, locale: locale)
    }
  }
#endif
