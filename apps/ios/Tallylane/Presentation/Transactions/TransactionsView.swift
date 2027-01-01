import SwiftUI
import TallylanePrototype

struct TransactionsView: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.locale) private var locale
  @State private var server = SepayAccountModel.live()
  @State private var selectedServerTransaction: SepayTransaction?
  #if DEBUG
    var recorded: [SyntheticManualEntry.Record] = []
    var drafts: [SyntheticManualEntry.DraftRecord] = []
    var editorStore: SyntheticManualEntry.MemoryStore?
    var onOpenDraft: ((UUID) -> Void)?
    var onChange: (() -> Void)?
    @State private var selectedRecordID: UUID?
  #endif

  var body: some View {
    List {
      #if DEBUG
        if editorStore?.unavailable == true {
          Label("ledger.unavailable", systemImage: "exclamationmark.triangle")
            .foregroundStyle(.secondary)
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
                  VStack(alignment: .leading, spacing: 3) {
                    Text("entry.drafts.inbox.item").font(.subheadline.weight(.semibold))
                    Text(
                      verbatim: entry.draft.note.isEmpty ? entry.draft.amountText : entry.draft.note
                    )
                    .font(.caption).foregroundStyle(PrototypeTheme.secondaryText)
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
              Button {
                selectedRecordID = record.id
              } label: {
                RecordedTransactionRow(record: record, showsDisclosure: true)
              }
              .buttonStyle(.plain)
              .modifier(CollectionRowStyle())
              .accessibilityIdentifier("transactions.recorded.\(record.id)")
            }
          } header: {
            CollectionSectionTitle(title: "transactions.recorded")
          }
        }
      #endif
      serverSections
      ForEach(store.sources) { source in
        NavigationLink {
          SourceDetailView(source: source)
        } label: {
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
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .navigationLinkIndicatorVisibility(.hidden)
    .accessibilityIdentifier("transactions.content")
    .modifier(MainPageStyle(title: "navigation.transactions"))
    #if DEBUG
      .navigationDestination(item: $selectedRecordID) { id in
        if let record = recorded.first(where: { $0.id == id }) {
          RecordedTransactionDetail(record: record, store: editorStore, onChange: onChange)
        }
      }
    #endif
    .task {
      server.loadCache()
      await server.refresh()
    }
    .refreshable { await server.refresh() }
    .onServerCacheInvalidated {
      server.resetAfterCacheInvalidation()
    }
    .sheet(item: $selectedServerTransaction) { transaction in
      ServerTransactionDetailSheet(transaction: transaction, all: server.transactions)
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
    Dictionary(grouping: server.transactions, by: \.sourceLabel)
      .map { ServerTransactionGroup(source: $0.key, items: $0.value) }
      .sorted { $0.source.localizedCaseInsensitiveCompare($1.source) == .orderedAscending }
  }

  @ViewBuilder private var serverSections: some View {
    Section {
      if !server.isConfigured && server.transactions.isEmpty {
        Text("transactions.server.notConfigured")
          .foregroundStyle(.secondary)
      } else if server.isLoading && server.transactions.isEmpty {
        ServerLoadingRow()
      } else if server.transactions.isEmpty && server.lastError == nil {
        Text("transactions.server.empty")
          .foregroundStyle(.secondary)
      }
      if let lastError = server.lastError, lastError != .notConfigured {
        ServerErrorBanner(title: LocalizedStringKey(lastError.messageKey))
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
          .disabled(server.isLoading)
          .accessibilityIdentifier("transactions.server.retry")
        }
      }
      if server.isShowingStaleCache
        || (!server.isConfigured && !server.transactions.isEmpty)
      {
        ServerCachedBanner(title: "transactions.server.cached")
          .accessibilityIdentifier("transactions.server.cached")
      }
    } header: {
      CollectionSectionTitle(title: "transactions.server")
    } footer: {
      Text("transactions.server.footer")
    }

    ForEach(serverGroups) { group in
      Section {
        ForEach(group.items) { transaction in
          Button {
            selectedServerTransaction = transaction
          } label: {
            TransactionRow(
              title: Text(verbatim: transaction.displayTitle),
              date: Text(verbatim: subtitle(for: transaction)),
              amount: Text(verbatim: transaction.displayAmount(locale: locale)),
              inflow: transaction.direction != .outgoing,
              showsDisclosure: true,
              possibleDuplicate: transaction.possibleDuplicate)
          }
          .buttonStyle(.plain)
          .modifier(CollectionRowStyle())
          .accessibilityIdentifier("transactions.server.\(transaction.id)")
        }
      } header: {
        Text(verbatim: group.source)
          .font(.footnote.weight(.semibold))
          .foregroundStyle(PrototypeTheme.secondaryText)
          .textCase(nil)
          .accessibilityAddTraits(.isHeader)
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
        .disabled(server.isLoading)
        .accessibilityIdentifier("transactions.server.loadMore")
      }
    }
  }

  private func subtitle(for transaction: SepayTransaction) -> String {
    [transaction.displayDate, transaction.sourceLabel]
      .compactMap { $0 }
      .joined(separator: " · ")
  }
}

private struct TransactionRow: View {
  let title: Text
  let date: Text
  let amount: Text
  var inflow = false
  var showsDisclosure = false
  var possibleDuplicate = false
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    CompactRow(
      symbol: inflow ? "arrow.down.left" : "arrow.up.right",
      symbolColor: inflow ? PrototypeTheme.success : PrototypeTheme.secondaryText,
      showsDisclosure: showsDisclosure
    ) {
      let layout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
      layout {
        VStack(alignment: .leading, spacing: 3) {
          title
            .font(.subheadline.weight(.semibold))
            .modifier(CompactRowText(lines: 2))
          date
            .font(.caption)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .modifier(CompactRowText())
          if possibleDuplicate {
            Text("transactions.possibleDuplicate")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.orange)
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(Color.orange.opacity(0.12), in: Capsule())
              .modifier(CompactRowText())
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        amount
          .font(.subheadline.weight(.medium))
          .monospacedDigit()
          .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
          .layoutPriority(1)
      }
    }
  }
}

private struct ServerTransactionDetailSheet: View {
  let transaction: SepayTransaction
  let all: [SepayTransaction]
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  private var canonical: SepayTransaction? {
    guard let id = transaction.possibleDuplicateOfId else { return nil }
    return all.first { $0.id == id }
  }

  var body: some View {
    NavigationStack {
      List {
        if transaction.possibleDuplicate {
          Section {
            Label("transactions.possibleDuplicate", systemImage: "exclamationmark.triangle")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(.orange)
            Text("transactions.detail.reviewBody")
              .font(.footnote)
              .foregroundStyle(.secondary)
            if let id = transaction.possibleDuplicateOfId {
              LabeledContent("transactions.detail.canonical") {
                Text(verbatim: canonical?.displayTitle ?? id.uuidString)
                  .multilineTextAlignment(.trailing)
              }
              .accessibilityIdentifier("transactions.detail.canonical")
            }
          } header: {
            Text("transactions.detail.reviewTitle")
          }
        }

        Section {
          Text(verbatim: transaction.displayTitle)
            .font(.headline)
          LabeledContent("transactions.detail.amount") {
            Text(verbatim: transaction.displayAmount(locale: locale))
              .font(.body.weight(.semibold))
              .monospacedDigit()
          }
          LabeledContent("transactions.detail.source") {
            Text(verbatim: transaction.sourceLabel)
          }
          if let bank = transaction.bankCode {
            LabeledContent("transactions.detail.bank") {
              Text(verbatim: bank)
            }
          }
          if let account = transaction.accountNumber {
            LabeledContent("transactions.detail.account") {
              Text(verbatim: account)
            }
          }
          if let reference = transaction.referenceCode {
            LabeledContent("transactions.detail.reference") {
              Text(verbatim: reference)
            }
          }
          if let time = transaction.displayDate {
            LabeledContent("transactions.detail.time") {
              Text(verbatim: time)
            }
          }
        } header: {
          Text("transactions.detail.title")
        }
      }
      .listStyle(.insetGrouped)
      .navigationTitle("transactions.detail.title")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close") { dismiss() }
        }
      }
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
        title: Text(verbatim: record.displayTitle),
        date: Text(verbatim: record.draft.dateText(locale: locale)),
        amount: Text(verbatim: record.signedAmount(locale: locale)),
        inflow: record.value.direction == .inflow,
        showsDisclosure: showsDisclosure)
    }
  }

  extension SyntheticManualEntry.Record {
    var displayTitle: String {
      if !draft.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return draft.note }
      return String(
        localized: String.LocalizationValue("entry.direction." + draft.direction.rawValue))
    }

    func signedAmount(locale: Locale) -> String {
      let signed = value.direction == .outflow ? -value.minorUnits : value.minorUnits
      return MinorUnitText.string(
        minorUnits: signed, currencyCode: value.currencyCode, locale: locale)
    }
  }
#endif
