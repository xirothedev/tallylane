import SwiftUI
import TallylanePrototype

extension AppShell {
  var overviewStack: some View {
    NavigationStack(path: $overviewPath) {
      Group {
        #if DEBUG
          OverviewView(
            recorded: recordedTransactions,
            showTransactions: { selectDestination(.transactions) },
            showInbox: { selectDestination(.inbox) },
            recordTransaction: createTransaction,
            connectSepay: { overviewPath.append(OverviewRoute.sepay) })
        #else
          OverviewView(
            showTransactions: { selectDestination(.transactions) },
            showInbox: { selectDestination(.inbox) },
            connectSepay: { overviewPath.append(OverviewRoute.sepay) })
        #endif
      }
      .toolbar {
        rootActions
        if !isRegularWidth {
          ToolbarItem(placement: .topBarTrailing) {
            Button {
              overviewPath.append(OverviewRoute.settings)
            } label: {
              ToolbarGlyphLabel(title: "navigation.settings", symbol: "person.crop.circle")
            }
            .accessibilityIdentifier("navigation.settings")
          }
        }
      }
      .navigationDestination(for: OverviewRoute.self) { route in
        switch route {
        case .settings: SettingsView()
        case .sepay: SepaySettingsView()
        }
      }
      .navigationDestination(for: PrototypeRoute.self) { route in
        routeContent(route, wide: false)
      }
    }
  }

  /// Search and the Agent, at the top of each iPhone destination.
  @ToolbarContentBuilder private var rootActions: some ToolbarContent {
    if !isRegularWidth {
      ToolbarItemGroup(placement: .topBarTrailing) {
        Button {
          selectDestination(.search)
        } label: {
          ToolbarGlyphLabel(title: "navigation.search", symbol: AppDestination.search.symbol)
        }
        .accessibilityIdentifier("navigation.search")
        compactAgentButton
      }
    }
  }

  var compactAgentButton: some View {
    Button(action: openCompactAgent) {
      ToolbarGlyphLabel(title: "navigation.chat", symbol: AppDestination.chat.symbol)
    }
    .accessibilityIdentifier("chat.open")
  }

  func openCompactAgent() {
    PrototypeHaptics.impact()
    mainChatPresented = true
  }

  func workStack(wide: Bool, onSelect: ((String) -> Void)?) -> some View {
    NavigationStack(path: $workPath) {
      WorkView(
        onSelect: onSelect, selectedID: wide ? selectedWorkID : nil,
        draftCount: draftCount, onOpenDrafts: openDrafts
      )
      .toolbar { rootActions }
      .navigationDestination(for: PrototypeRoute.self) { route in
        routeContent(route, wide: wide)
      }
    }
  }

  func inboxStack(wide: Bool, onSelect: ((String) -> Void)?) -> some View {
    NavigationStack(path: $inboxPath) {
      InboxView(
        onSelect: onSelect, selectedID: wide ? selectedInboxID : nil,
        draftEntries: draftEntries, onOpenDraft: openDraft
      )
      .toolbar { rootActions }
      .navigationDestination(for: PrototypeRoute.self) { route in
        routeContent(route, wide: wide)
      }
    }
  }

  @ViewBuilder func searchDestination(wide: Bool) -> some View {
    #if DEBUG
      SearchView(
        query: $searchQuery, path: $searchPath, focus: $searchFocused,
        onExit: isRegularWidth ? nil : { selectDestination(searchReturnDestination) },
        onOpenAgent: isRegularWidth ? nil : { openCompactAgent() },
        detail: { routeContent($0, wide: false) }, recorded: recordedTransactions,
        drafts: transactionDrafts, onOpenDraft: openDraft)
    #else
      SearchView(
        query: $searchQuery, path: $searchPath, focus: $searchFocused,
        onExit: isRegularWidth ? nil : { selectDestination(searchReturnDestination) },
        onOpenAgent: isRegularWidth ? nil : { openCompactAgent() },
        detail: { routeContent($0, wide: false) })
    #endif
  }

  var transactionsDestination: some View {
    NavigationStack(path: $transactionsPath) {
      Group {
        #if DEBUG
          TransactionsView(
            recorded: recordedTransactions, drafts: transactionDrafts,
            ledgerUnavailable: draftStore.unavailable, onOpenDraft: openDraft)
        #else
          TransactionsView()
        #endif
      }
      .toolbar { rootActions }
      .navigationDestination(for: PrototypeRoute.self) { route in
        routeContent(route, wide: false)
      }
    }
  }
}
