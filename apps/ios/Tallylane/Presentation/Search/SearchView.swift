import SwiftUI
import TallylanePrototype

struct SearchView<Detail: View>: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Binding var query: String
  @Binding var path: [PrototypeRoute]
  let focus: FocusState<Bool>.Binding
  @ViewBuilder let detail: (PrototypeRoute) -> Detail
  @Namespace private var transition
  #if DEBUG
    var recorded: [SyntheticManualEntry.Record] = []
    var drafts: [SyntheticManualEntry.DraftRecord] = []
    var editorStore: SyntheticManualEntry.MemoryStore?
    var onChange: (() -> Void)?
    var onOpenDraft: ((UUID) -> Void)?
    @State private var selectedRecord: SyntheticManualEntry.Record?
  #endif

  var body: some View {
    NavigationStack(path: $path) {
      VStack(spacing: 0) {
        if width == .regular {
          SearchField(query: $query, focus: focus)
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        resultPane
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("search.content")
      }
      .modifier(MainPageStyle(title: "navigation.search"))
      .navigationDestination(for: PrototypeRoute.self) { route in
        if reduceMotion || width == .regular {
          detail(route)
        } else {
          detail(route)
            .navigationTransition(.zoom(sourceID: route, in: transition))
        }
      }
    }
    #if DEBUG
      .sheet(item: $selectedRecord) { record in
        RecordedTransactionDetail(record: record, store: editorStore, onChange: onChange)
        .presentationSizing(.form)
        .presentationDragIndicator(.visible)
      }
    #endif
  }

  private var resultPane: some View {
    let hits = results
    return ZStack(alignment: .topLeading) {
      if hits.isEmpty {
        let emptyQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(alignment: .leading, spacing: 5) {
          Text(emptyQuery ? "search.prompt" : "search.empty")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
          if emptyQuery {
            Text("search.empty.body")
              .font(.subheadline)
              .foregroundStyle(PrototypeTheme.secondaryText)
          }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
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
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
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
          .matchedTransitionSource(id: route, in: transition)
      }
      .buttonStyle(.plain)
    } else if case .transaction(let id) = hit.kind, let source = store.source(id) {
      SourceDetailButton(
        source: source, willOpen: { focus.wrappedValue = false }, label: { resultLabel(hit) })
    } else {
      #if DEBUG
        if case .recorded(let record) = hit.kind {
          Button {
            focus.wrappedValue = false
            selectedRecord = record
          } label: {
            resultLabel(hit)
          }
          .buttonStyle(.plain)
        } else if case .draft(let id) = hit.kind {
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
    CompactRow(symbol: hit.symbol, symbolColor: PrototypeTheme.secondaryText) {
      VStack(alignment: .leading, spacing: 3) {
        Group {
          if let title = hit.customTitle {
            Text(verbatim: title)
          } else {
            Text(hit.title)
          }
        }
        .font(.subheadline.weight(.medium))
        .modifier(CompactRowText())
        Text(hit.kind.titleKey)
          .font(.caption)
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
    for item in store.inbox where matches(item.titleKey, needle) {
      hits.append(
        SearchHit(kind: .inbox(item.id), titleKey: item.titleKey, symbol: item.kind.symbol))
    }
    for source in store.sources where matches(source.titleKey, needle) {
      hits.append(
        SearchHit(
          kind: .transaction(source.id), titleKey: source.titleKey,
          symbol: AppDestination.transactions.symbol))
    }
    #if DEBUG
      for record in recorded {
        let fields = [
          record.displayTitle, record.value.category, record.value.accountID, record.value.sourceID,
        ]
        if fields.compactMap({ $0 }).contains(where: { $0.localizedStandardContains(needle) }) {
          hits.append(
            SearchHit(
              kind: .recorded(record), titleKey: "",
              symbol: AppDestination.transactions.symbol, customTitle: record.displayTitle))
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
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
      .localizedStandardContains(needle)
  }

}

struct SearchField: View {
  @Binding var query: String
  let focus: FocusState<Bool>.Binding
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    let field = HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(focus.wrappedValue ? PrototypeTheme.accent : .secondary)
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

    if reduceTransparency {
      field.background(PrototypeTheme.raised, in: Capsule())
        .overlay(Capsule().stroke(PrototypeTheme.separator))
    } else {
      field.glassEffect(.regular, in: Capsule())
    }
  }
}

private struct SearchHit: Identifiable {
  enum Kind {
    case work(String)
    case inbox(String)
    case transaction(String)
    #if DEBUG
      case recorded(SyntheticManualEntry.Record)
      case draft(UUID)
    #endif

    var titleKey: LocalizedStringKey {
      switch self {
      case .work: "search.kind.work"
      case .inbox: "search.kind.inbox"
      case .transaction: "search.kind.transaction"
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
      case .transaction: nil
      #if DEBUG
        case .recorded, .draft: nil
      #endif
      }
    }

    var id: String {
      switch self {
      case .work(let id): "work.\(id)"
      case .inbox(let id): "inbox.\(id)"
      case .transaction(let id): "transaction.\(id)"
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
  var customTitle: String? = nil

  var id: String { kind.id }
  var title: LocalizedStringKey { LocalizedStringKey(titleKey) }
}
