import SwiftUI
import TallylanePrototype

struct SearchView: View {
  var onSelectWork: ((String) -> Void)?
  var onSelectInbox: ((String) -> Void)?
  @Environment(PrototypeStore.self) private var store
  @State private var query = ""
  @State private var selectedRoute: SearchRoute?
  @State private var selectedSource: PrototypeSource?
  @Environment(\.prototypeWide) private var wide

  var body: some View {
    let hits = results
    VStack(spacing: 0) {
      // Keep the field outside the result-state switch so changing results
      // never recreates it and steals keyboard focus mid-typing.
      TextField("search.prompt", text: $query)
        .textFieldStyle(.roundedBorder)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityIdentifier("search.field")
      Group {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          ContentUnavailableView(
            "search.prompt", systemImage: "magnifyingglass", description: Text("search.empty.body"))
        } else if hits.isEmpty {
          ContentUnavailableView(
            "search.empty", systemImage: "magnifyingglass", description: Text("search.empty.body"))
        } else {
          List(hits) { hit in
            Button {
              open(hit)
            } label: {
              CompactRow(symbol: hit.kind.symbol, symbolColor: .secondary) {
                VStack(alignment: .leading, spacing: 2) {
                  Text(hit.kind.titleKey)
                    .font(.caption)
                    .foregroundStyle(PrototypeTheme.secondaryText)
                  Group {
                    if let title = hit.customTitle {
                      Text(verbatim: title)
                    } else {
                      Text(hit.title)
                    }
                  }
                  .font(.body.weight(.semibold))
                  .foregroundStyle(.primary)
                }
              }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.row.\(hit.id)")
          }
          .listStyle(.plain)
          .scrollContentBackground(.hidden)
        }
      }
      .accessibilityIdentifier("search.content")
    }
    .modifier(MainPageStyle(title: "navigation.search"))
    .sheet(item: $selectedRoute) { route in
      NavigationStack {
        Group {
          switch route {
          case .work(let id): WorkDetailView(itemID: id)
          case .inbox(let id): InboxDetailView(itemID: id)
          }
        }
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("action.close") { selectedRoute = nil }
              .accessibilityIdentifier("search.detail.close")
          }
        }
        .navigationDestination(for: PrototypeRoute.self) { destination in
          switch destination {
          case .work(let id): WorkDetailView(itemID: id)
          case .inbox(let id): InboxDetailView(itemID: id)
          case .section(let section): WorkSectionView(section: section)
          }
        }
      }
    }
    .sheet(item: $selectedSource) { source in
      SourceDetailView(source: source)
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
          id: "work.\(item.id)", kind: .work(item.id), titleKey: item.titleKey,
          customTitle: item.customTitle))
    }
    for item in store.inbox where matches(item.titleKey, needle) {
      hits.append(SearchHit(id: "inbox.\(item.id)", kind: .inbox(item.id), titleKey: item.titleKey))
    }
    for source in store.sources where matches(source.titleKey, needle) {
      hits.append(
        SearchHit(
          id: "transaction.\(source.id)", kind: .transaction(source.id), titleKey: source.titleKey))
    }
    return hits
  }

  private func matches(_ key: String, _ needle: String) -> Bool {
    Bundle.main.localizedString(forKey: key, value: nil, table: nil)
      .localizedStandardContains(needle)
  }

  private func open(_ hit: SearchHit) {
    switch hit.kind {
    case .work(let id):
      if wide { onSelectWork?(id) } else { selectedRoute = .work(id) }
    case .inbox(let id):
      if wide { onSelectInbox?(id) } else { selectedRoute = .inbox(id) }
    case .transaction(let id): selectedSource = store.source(id)
    }
  }
}

private enum SearchRoute: Identifiable {
  case work(String)
  case inbox(String)

  var id: String {
    switch self {
    case .work(let id): "work.\(id)"
    case .inbox(let id): "inbox.\(id)"
    }
  }
}

private struct SearchHit: Identifiable {
  enum Kind {
    case work(String)
    case inbox(String)
    case transaction(String)

    var titleKey: LocalizedStringKey {
      switch self {
      case .work: "search.kind.work"
      case .inbox: "search.kind.inbox"
      case .transaction: "search.kind.transaction"
      }
    }

    var symbol: String {
      switch self {
      case .work: "circle"
      case .inbox: "tray"
      case .transaction: "banknote"
      }
    }
  }

  let id: String
  let kind: Kind
  let titleKey: String
  var customTitle: String? = nil

  var title: LocalizedStringKey { LocalizedStringKey(titleKey) }
}
