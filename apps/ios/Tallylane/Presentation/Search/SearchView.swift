import SwiftUI
import TallylanePrototype

struct SearchView<Detail: View>: View {
  @Environment(\.locale) private var locale
  @Environment(PrototypeStore.self) private var store
  @Environment(SepayAccountModel.self) private var server
  @State private var openedTransaction: SepayTransaction?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Binding var query: String
  @Binding var path: [PrototypeRoute]
  let focus: FocusState<Bool>.Binding
  /// Leaves Search; nil where the sidebar does that.
  var onExit: (() -> Void)?
  /// Opens the Agent; nil where the sidebar does that.
  var onOpenAgent: (() -> Void)?
  @ViewBuilder let detail: (PrototypeRoute) -> Detail
  #if DEBUG
    var recorded: [SyntheticManualEntry.Record] = []
    var drafts: [SyntheticManualEntry.DraftRecord] = []
    var onOpenDraft: ((UUID) -> Void)?
  #endif

  var body: some View {
    NavigationStack(path: $path) {
      VStack(spacing: 0) {
        SearchField(query: $query, focus: focus)
          .frame(maxWidth: 560)
          .padding(.horizontal, Metrics.margin)
          .padding(.vertical, Metrics.gap)
          .frame(maxWidth: .infinity, alignment: .leading)
        resultPane
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("search.content")
      }
      .modifier(MainPageStyle(title: "navigation.search", opensFromPage: true))
      .toolbar {
        if let onExit {
          ToolbarItem(placement: .topBarLeading) {
            Button("search.exit", systemImage: "chevron.backward", action: onExit)
              .tint(.primary)
              .accessibilityIdentifier("search.exit")
          }
        }
        if let onOpenAgent {
          ToolbarItem(placement: .topBarTrailing) {
            Button(action: onOpenAgent) {
              ToolbarGlyphLabel(title: "navigation.chat", symbol: AppDestination.chat.symbol)
            }
            .accessibilityIdentifier("chat.open")
          }
        }
      }
      .navigationDestination(for: PrototypeRoute.self) { route in detail(route) }
    }
    .task { if server.isConfigured { await server.refreshIfNeeded() } else { server.loadCache() } }
    .sheet(item: $openedTransaction) { transaction in
      ServerTransactionDetailSheet(transaction: transaction, model: server)
        .presentationDetents([.medium, .large])
    }
  }

  private var resultPane: some View {
    let hits = results
    return ZStack(alignment: .topLeading) {
      if hits.isEmpty {
        let emptyQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(alignment: .leading, spacing: Metrics.gapTight) {
          Text(emptyQuery ? "search.prompt" : "search.empty")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
          Text(emptyQuery ? "search.empty.body" : "search.noResults.body")
            .font(.subheadline)
            .foregroundStyle(PrototypeTheme.secondaryText)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, Metrics.gapSection)
        .accessibilityIdentifier(emptyQuery ? "search.ready" : "search.no-results")
        .transition(.opacity)
      } else {
        List {
          Section {
            ForEach(hits) { hit in
              resultRow(hit)
                .modifier(CollectionRowStyle())
                .accessibilityIdentifier("search.row.\(hit.id)")
            }
          } header: {
            CollectionSectionTitle(title: "search.results")
          }
        }
        .feedListStyle()
        .scrollDismissesKeyboard(.interactively)
        .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hits.isEmpty)
  }

  @ViewBuilder private func resultRow(_ hit: SearchHit) -> some View {
    if let route = hit.kind.route {
      Button {
        focus.wrappedValue = false
        path.append(route)
      } label: {
        resultLabel(hit)
      }
      .buttonStyle(.plain)
    } else if case .synced(let transaction) = hit.kind {
      Button {
        focus.wrappedValue = false
        openedTransaction = transaction
      } label: {
        resultLabel(hit)
      }
      .buttonStyle(.plain)
    } else {
      #if DEBUG
        if case .draft(let id) = hit.kind {
          Button {
            focus.wrappedValue = false
            onOpenDraft?(id)
          } label: {
            resultLabel(hit)
          }
          .buttonStyle(.plain)
        }
      #endif
    }
  }

  private func resultLabel(_ hit: SearchHit) -> some View {
    CompactRow(
      symbol: hit.symbol, symbolColor: hit.symbolColor ?? PrototypeTheme.secondaryText,
      showsDisclosure: true
    ) {
      VStack(alignment: .leading, spacing: Metrics.gapTight) {
        Group {
          if let title = hit.customTitle {
            Text(verbatim: title)
          } else {
            Text(hit.title)
          }
        }
        .font(.subheadline.weight(.semibold))
        .modifier(CompactRowText(lines: 2))
        Text(hit.kind.titleKey)
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .modifier(CompactRowText())
      }
    }
  }

  private var results: [SearchHit] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty else { return [] }
    var hits: [SearchHit] = []
    for item in store.visibleWork
    where
      item.customTitle?.localizedStandardContains(needle) ?? matches(item.titleKey, needle)
    {
      hits.append(
        SearchHit(
          kind: .work(item.id), titleKey: item.titleKey, symbol: item.status.symbol,
          customTitle: item.customTitle))
    }
    for document in store.documents
    where document.title.localizedStandardContains(needle)
      || document.body.localizedStandardContains(needle)
    {
      hits.append(
        .init(
          kind: .document(document.id), titleKey: "", symbol: "doc.text",
          customTitle: document.title))
    }
    for project in store.projects where project.title.localizedStandardContains(needle) {
      hits.append(
        .init(
          kind: .project(project.id), titleKey: "", symbol: project.icon.symbol,
          customTitle: project.title, symbolColor: project.tint.color))
    }
    for item in store.orderedInbox where matches(item.titleKey, needle) {
      hits.append(
        SearchHit(kind: .inbox(item.id), titleKey: item.titleKey, symbol: item.kind.symbol))
    }
    for source in store.sources where matches(source.titleKey, needle) {
      hits.append(
        SearchHit(
          kind: .transaction(source.id), titleKey: source.titleKey,
          symbol: AppDestination.transactions.symbol))
    }
    for transaction in server.newestFirst where transaction.matches(needle) {
      hits.append(
        SearchHit(
          kind: .synced(transaction), titleKey: "",
          symbol: AppDestination.transactions.symbol, customTitle: transaction.displayTitle))
    }
    #if DEBUG
      for record in recorded {
        let title = record.displayTitle(locale: locale)
        let fields = [
          title, record.value.category, record.value.accountID, record.value.sourceID,
        ]
        if fields.compactMap({ $0 }).contains(where: { $0.localizedStandardContains(needle) }) {
          hits.append(
            SearchHit(
              kind: .recorded(record), titleKey: "",
              symbol: AppDestination.transactions.symbol, customTitle: title))
        }
      }
      for draft in drafts {
        let fields = [
          draft.draft.note, draft.draft.amountText, draft.draft.category,
          draft.draft.account, draft.draft.source,
        ]
        if fields.contains(where: { $0.localizedStandardContains(needle) }) {
          hits.append(
            .init(
              kind: .draft(draft.id), titleKey: "entry.drafts.inbox.item",
              symbol: "doc.badge.clock",
              customTitle: draft.draft.note.isEmpty ? nil : draft.draft.note))
        }
      }
    #endif
    return hits
  }

  private func matches(_ key: String, _ needle: String) -> Bool {
    locale.appString(String.LocalizationValue(key))
      .localizedStandardContains(needle)
  }

}

struct SearchField: View {
  @Binding var query: String
  let focus: FocusState<Bool>.Binding

  var body: some View {
    let field = HStack(spacing: 8) {
      PrototypeGlyph(symbol: "magnifyingglass")
        .frame(width: 17, height: 17)
        .foregroundStyle(focus.wrappedValue ? PrototypeTheme.accent : PrototypeTheme.secondaryText)
        .accessibilityHidden(true)
      TextField("search.prompt", text: $query)
        .textFieldStyle(.plain)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.search)
        .focused(focus)
        .onSubmit { focus.wrappedValue = false }
        .accessibilityLabel(Text("navigation.search"))
        .accessibilityIdentifier("search.field")
      if !query.isEmpty {
        Button {
          query = ""
          focus.wrappedValue = true
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(PrototypeTheme.secondaryText)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("search.clear"))
        .accessibilityIdentifier("search.clear")
      }
    }
    .padding(.leading, 14)
    .padding(.trailing, query.isEmpty ? 14 : 2)
    .frame(minHeight: 52)
    .task {
      if query.isEmpty { focus.wrappedValue = true }
    }

    field.modifier(
      GlassControlSurface(shape: Capsule(), interactive: false, compactControls: false))
  }
}

private struct SearchHit: Identifiable {
  enum Kind {
    case work(String)
    case inbox(String)
    case transaction(String)
    case synced(SepayTransaction)
    case document(UUID)
    case project(UUID)
    #if DEBUG
      case recorded(SyntheticManualEntry.Record)
      case draft(UUID)
    #endif

    var titleKey: LocalizedStringKey {
      switch self {
      case .work: "search.kind.work"
      case .inbox: "search.kind.inbox"
      case .transaction, .synced: "search.kind.transaction"
      case .document: "document.singular"
      case .project: "task.project"
      #if DEBUG
        case .recorded: "search.kind.transaction"
        case .draft: "entry.drafts.inbox.item"
      #endif
      }
    }

    var route: PrototypeRoute? {
      switch self {
      case .work(let id): .work(id)
      case .inbox(let id): .inbox(id)
      case .transaction(let id): .source(id)
      case .synced: nil
      case .document(let id): .document(id)
      case .project(let id): .project(id)
      #if DEBUG
        case .recorded(let record): .recordedTransaction(record.id)
        case .draft: nil
      #endif
      }
    }

    var id: String {
      switch self {
      case .work(let id): "work.\(id)"
      case .inbox(let id): "inbox.\(id)"
      case .transaction(let id): "transaction.\(id)"
      case .synced(let transaction): "synced.\(transaction.id)"
      case .document(let id): "document.\(id)"
      case .project(let id): "project.\(id)"
      #if DEBUG
        case .recorded(let record): "recorded.\(record.id)"
        case .draft(let id): "draft.\(id)"
      #endif
      }
    }
  }

  let kind: Kind
  let titleKey: String
  let symbol: String
  var customTitle: String?
  var symbolColor: Color?

  var id: String { kind.id }
  var title: LocalizedStringKey { LocalizedStringKey(titleKey) }
}
