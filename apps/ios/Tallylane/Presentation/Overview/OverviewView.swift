import SwiftUI
import TallylanePrototype

/// The first screen: what was spent this month, what is still to come, and what needs a decision.
///
/// Without a server it shows labelled sample data.
struct OverviewView: View {
  #if DEBUG
    var recorded: [SyntheticManualEntry.Record] = []
  #endif
  let showTransactions: () -> Void
  let showInbox: () -> Void
  /// Nil when this build cannot record a transaction.
  var recordTransaction: (() -> Void)?
  let connectSepay: () -> Void
  @Environment(SepayAccountModel.self) private var server
  @Environment(PrototypeStore.self) private var store
  @Environment(\.locale) private var locale
  @Environment(\.horizontalSizeClass) private var width
  @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 40.0
  @State private var opened: SepayTransaction?

  private var isSample: Bool { !server.isConfigured }

  private var typed: [OverviewSummary.Item] {
    #if DEBUG
      recorded.map { OverviewSummary.Item(recorded: $0, locale: locale) }
    #else
      []
    #endif
  }

  private var summary: OverviewSummary? {
    if isSample {
      let samples = store.sources.map {
        OverviewSummary.Item(
          sample: $0, title: locale.appString(String.LocalizationValue($0.titleKey)))
      }
      return try? OverviewSummary(
        items: samples + typed, upcoming: OverviewSummary.sampleUpcoming,
        now: OverviewSummary.sampleNow(
          samples: samples.map(\.date), typed: typed.map(\.date), now: Date()),
        isComplete: true)
    }
    // Upcoming expenses have no server source yet, so say so instead of showing samples.
    return try? OverviewSummary(
      items: server.transactions.compactMap { OverviewSummary.Item(synced: $0) } + typed,
      unreadable: server.transactions.filter(\.hasUnreadableSpending).map(\.occurredDate),
      upcoming: [], now: Date(), isComplete: server.isComplete)
  }

  var body: some View {
    let summary = summary
    Group {
      if let summary {
        if summary.recent.isEmpty && !server.isLoading && server.lastError == nil {
          empty
        } else {
          content(summary)
        }
      } else {
        ContentUnavailableView("forecast.unavailable", systemImage: "exclamationmark.triangle")
      }
    }
    .modifier(MainPageStyle(title: "overview.title", offersDebugMenu: width == .regular))
    .environment(\.timeZone, OverviewSummary.timeZone)
    .task {
      guard !isSample else { return }
      await server.refreshIfNeeded()
    }
    .refreshable { await server.refresh() }
    .navigationDestination(for: Spending.self) { _ in
      List(summary?.spending ?? []) { itemRow($0) }
        .groupedListStyle()
        .navigationLinkIndicatorVisibility(.hidden)
        .modifier(CompactDockClearance())
        .navigationTitle("overview.spent")
        .navigationBarTitleDisplayMode(.inline)
    }
    .sheet(item: $opened) { transaction in
      ServerTransactionDetailSheet(transaction: transaction, model: server)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
  }

  /// Opens the expenses behind the spent figure.
  private struct Spending: Hashable {}

  private var empty: some View {
    ContentUnavailableView {
      Label("overview.empty.title", systemImage: "chart.bar")
    } description: {
      Text(recordTransaction == nil ? "overview.empty.connect.body" : "overview.empty.body")
    } actions: {
      if let recordTransaction {
        Button("dock.transaction", action: recordTransaction)
          .primaryActionStyle()
          .accessibilityIdentifier("overview.empty.record")
      }
      Button("overview.empty.connect", action: connectSepay)
        .frame(minHeight: Metrics.rowMin)
        .accessibilityIdentifier("overview.empty.connect")
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("overview.empty")
  }

  private func content(_ summary: OverviewSummary) -> some View {
    List {
      if let error = server.lastError, error != .notConfigured {
        ServerErrorBanner(title: LocalizedStringKey(error.messageKey))
      }
      figures(summary)
      decisions
      Section("overview.upcoming") {
        if summary.upcoming.isEmpty {
          Text("overview.upcoming.none").foregroundStyle(PrototypeTheme.secondaryText)
        }
        ForEach(summary.upcoming) { upcomingRow($0) }
      }
      Section("overview.recent") {
        ForEach(summary.recent.prefix(3)) { itemRow($0) }
        Button("overview.recent.all", action: showTransactions)
          .accessibilityIdentifier("overview.recent.all")
      }
    }
    .groupedListStyle()
    .navigationLinkIndicatorVisibility(.hidden)
    .accessibilityIdentifier("overview.content")
  }

  private func figures(_ summary: OverviewSummary) -> some View {
    Section {
      NavigationLink(value: Spending()) { spent(summary) }
        .accessibilityIdentifier("overview.spent")
      if summary.pendingCount > 0 {
        NavigationLink(value: PrototypeRoute.transactionReview) {
          HStack(spacing: Metrics.gapRow) {
            Text("overview.pending.excluded \(summary.pendingCount)")
              .frame(maxWidth: .infinity, alignment: .leading)
            PrototypeDisclosureIndicator()
          }
          .font(.subheadline)
          .foregroundStyle(PrototypeTheme.warning)
        }
        .accessibilityIdentifier("overview.pending")
      }
      LabeledContent("overview.remaining") {
        if let remaining = summary.remainingMinorUnits {
          money(remaining)
        } else {
          Text("overview.total.incomplete")
        }
      }
      LabeledContent("overview.total") {
        if let total = summary.totalMinorUnits {
          money(total)
        } else {
          Text("overview.total.incomplete")
        }
      }
    } header: {
      if isSample { Text("overview.sample") }
    } footer: {
      VStack(alignment: .leading, spacing: Metrics.gapTight) {
        if summary.unreadableCount > 0 { Text("overview.unreadable") }
        if summary.mayCountTwice { Text("overview.overlap") }
        if !isSample && !server.isComplete && !server.isLoading {
          Text("overview.feed.incomplete")
        }
        if summary.totalMinorUnits == nil { Text("overview.total.missing") }
      }
    }
  }

  @ViewBuilder private var decisions: some View {
    let items = store.pendingInbox
    if !server.pendingReview.isEmpty || !items.isEmpty {
      Section("overview.decisions") {
        if !server.pendingReview.isEmpty {
          NavigationLink(value: PrototypeRoute.transactionReview) {
            PendingReviewRow(count: server.pendingReview.count)
          }
          .modifier(GroupedRowInsets())
          .accessibilityIdentifier("overview.review")
        }
        ForEach(items.prefix(2)) { item in
          NavigationLink(value: PrototypeRoute.inbox(item.id)) {
            CompactRow(
              symbol: item.kind.symbol, symbolColor: PrototypeTheme.accent, showsDisclosure: true
            ) {
              Text(LocalizedStringKey(item.titleKey))
                .font(.subheadline.weight(.semibold))
                .modifier(CompactRowText(lines: 2))
            }
          }
          .modifier(GroupedRowInsets())
          .accessibilityIdentifier("overview.decision.\(item.id)")
        }
        if items.count > 2 {
          Button("overview.decisions.all", action: showInbox)
            .accessibilityIdentifier("overview.decisions.all")
        }
      }
    }
  }

}

extension OverviewView {
  private func spent(_ summary: OverviewSummary) -> some View {
    HStack(spacing: Metrics.gapRow) {
      VStack(alignment: .leading, spacing: Metrics.gapTight) {
        Text(verbatim: heading(for: summary.month))
          .font(.subheadline)
          .foregroundStyle(PrototypeTheme.secondaryText)
        Text("overview.spent").font(.headline)
        ForEach(summary.spent, id: \.currency) { total in
          Text(
            verbatim: MinorUnitText.string(
              minorUnits: total.minorUnits, currencyCode: total.currency, locale: locale)
          )
          .monospacedDigit()
          .font(.system(size: amountSize, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.5)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      PrototypeDisclosureIndicator()
    }
    .padding(.vertical, Metrics.gap)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private func itemRow(_ item: OverviewSummary.Item) -> some View {
    switch item.id {
    case .sample(let id):
      NavigationLink(value: PrototypeRoute.source(id)) { itemLabel(item) }
        .modifier(GroupedRowInsets())
    case .synced(let id):
      Button {
        opened = server.transactions.first { $0.id == id }
      } label: {
        itemLabel(item)
      }
      .buttonStyle(.plain)
      .modifier(GroupedRowInsets())
      .accessibilityIdentifier("overview.synced.\(id)")
    case .recorded(let id):
      NavigationLink(value: PrototypeRoute.recordedTransaction(id)) { itemLabel(item) }
        .modifier(GroupedRowInsets())
    }
  }

  private func itemLabel(_ item: OverviewSummary.Item) -> some View {
    TransactionRow(
      title: Text(verbatim: item.title),
      date: Text(item.date, format: .dateTime.day().month(.abbreviated)),
      amount: Text(
        verbatim: MinorUnitText.signed(
          minorUnits: item.minorUnits, inflow: item.inflow, currencyCode: item.currency,
          locale: locale)),
      inflow: item.inflow,
      showsDisclosure: true,
      status: item.status == .pending ? "review.unconfirmed" : nil)
  }

  private func upcomingRow(_ item: OverviewSummary.Upcoming) -> some View {
    let source: LocalizedStringKey =
      item.confirmed ? "forecast.landing.known" : "forecast.landing.estimated"
    return TransactionRow(
      title: Text(LocalizedStringKey("forecast.landing." + item.id)),
      date: Text(item.minorUnits == nil ? "overview.upcoming.missing" : source),
      amount: item.minorUnits.map { money($0) } ?? Text(verbatim: ""),
      symbol: item.symbol
    )
    .modifier(GroupedRowInsets())
  }

  /// Vietnamese month names start in lower case; a heading does not.
  private func heading(for month: Date) -> String {
    var style = Date.FormatStyle.dateTime.month(.wide).year().locale(locale)
    style.timeZone = OverviewSummary.timeZone
    let text = month.formatted(style)
    return text.prefix(1).uppercased() + text.dropFirst()
  }

  private func money(_ minorUnits: Int64) -> Text {
    Text(
      verbatim: MinorUnitText.string(minorUnits: minorUnits, currencyCode: "VND", locale: locale)
    )
    .monospacedDigit()
  }
}
