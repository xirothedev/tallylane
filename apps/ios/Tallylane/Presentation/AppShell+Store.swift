import SwiftUI
import TallylanePrototype

extension AppShell {
  @MainActor static func makeStore() -> PrototypeStore {
    #if DEBUG
      let arguments = ProcessInfo.processInfo.arguments
      if arguments.contains("-prototype-personal-work-unavailable") {
        return PrototypeStore(
          arguments: arguments, personalPersistence: UnavailablePersonalWorkDatabase())
      }
      let prefix = "dev.xirothedev.tallylane.test.greeting."
      if let index = arguments.firstIndex(of: "-prototype-greeting-suite"),
        arguments.indices.contains(index + 1)
      {
        let suite = arguments[index + 1]
        if suite.hasPrefix(prefix), UUID(uuidString: String(suite.dropFirst(prefix.count))) != nil,
          let preferences = UserDefaults(suiteName: suite)
        {
          return PrototypeStore(
            arguments: arguments, preferences: preferences, preferencesDomain: suite)
        }
      }
      var persistence: (any PersonalWorkPersistence)?
      if let flag = arguments.firstIndex(of: "-personal-work-test-store"),
        arguments.indices.contains(flag + 1), let id = UUID(uuidString: arguments[flag + 1])
      {
        persistence = openPersonalWork(testID: id)
      } else if !arguments.contains(where: {
        $0.hasPrefix("-prototype-") || $0.hasPrefix("-debug-")
      }) {
        persistence = openPersonalWork()
      }
      return PrototypeStore(
        arguments: arguments, preferences: .standard,
        preferencesDomain: Bundle.main.bundleIdentifier, personalPersistence: persistence)
    #else
      return PrototypeStore(
        preferences: .standard, preferencesDomain: Bundle.main.bundleIdentifier,
        personalPersistence: openPersonalWork())
    #endif
  }

  static func openPersonalWork(testID: UUID? = nil) -> any PersonalWorkPersistence {
    do { return try PersonalWorkDatabase.forApp(testID: testID) } catch {
      return UnavailablePersonalWorkDatabase()
    }
  }

  var colorScheme: ColorScheme? {
    switch store.appearance {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }
}

enum AppDestination: String, CaseIterable, Identifiable {
  case overview, transactions, inbox, work, documents, chat, search, settings
  var id: Self { self }
  var title: LocalizedStringKey {
    switch self {
    case .overview: "overview.title"
    case .work: "navigation.work"
    case .inbox: "navigation.inbox"
    case .chat: "navigation.chat"
    case .search: "navigation.search"
    case .transactions: "navigation.transactions"
    case .documents: "navigation.documents"
    case .settings: "navigation.settings"
    }
  }
  var symbol: String {
    switch self {
    case .overview: "chart.bar"
    case .work: "checklist"
    case .inbox: "tray"
    case .chat: "ellipsis.bubble"
    case .search: "magnifyingglass"
    case .transactions: "list.bullet.rectangle"
    case .documents: "doc.on.doc"
    case .settings: "gearshape"
    }
  }
  var accessibilityID: String { "navigation.\(rawValue)" }
}

/// Pages pushed on Overview that are not records.
enum OverviewRoute: Hashable { case settings, sepay }

/// A saved transaction draft shown in Inbox; one entry per saved draft.
struct DraftInboxEntry: Identifiable {
  let id: UUID
  let summary: String
}

struct OpenMainTriggerInboxKey: EnvironmentKey {
  static let defaultValue: (String) -> Void = { _ in }
}

extension EnvironmentValues {
  var openMainTriggerInbox: (String) -> Void {
    get { self[OpenMainTriggerInboxKey.self] }
    set { self[OpenMainTriggerInboxKey.self] = newValue }
  }
}
