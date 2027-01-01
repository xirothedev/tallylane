import SwiftUI
import TallylanePrototype

extension AppLanguage {
  var settingsTitle: LocalizedStringKey {
    switch self {
    case .system: "settings.language.system"
    case .vietnamese: "settings.language.vi"
    case .english: "settings.language.en"
    }
  }
}

struct LanguageSettingsView: View {
  @Environment(\.appLanguage) private var language
  @Environment(\.locale) private var locale

  var body: some View {
    List {
      ForEach(AppLanguage.allCases, id: \.self) { option in
        Button {
          language.wrappedValue = option
          PrototypeHaptics.selection()
        } label: {
          HStack {
            Text(option.settingsTitle)
            Spacer()
            if language.wrappedValue == option {
              Image(systemName: "checkmark")
                .accessibilityHidden(true)
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(language.wrappedValue == option ? .isSelected : [])
        .accessibilityIdentifier("settings.language.\(option.rawValue)")
      }
    }
    .groupedListStyle()
    .modifier(CompactDockClearance())
    .navigationTitle(locale.appString("settings.language"))
    .toolbarTitleDisplayMode(.inline)
  }
}

struct PrivacyNoticeView: View {
  var body: some View {
    List {
      Section("settings.privacy.storage.title") {
        Text("settings.privacy.storage.body")
        Text("settings.privacy.processing.body")
        #if DEBUG
          Text("settings.privacy.debug.body")
        #endif
      }
      Section("settings.privacy.diagnostics.title") {
        Text("diagnostics.local")
      }
      Section("settings.privacy.deletion.title") {
        Text("settings.privacy.deletion.body")
        Text("settings.privacy.backups.body")
      }
    }
    .groupedListStyle()
    .modifier(CompactDockClearance())
    .navigationTitle("settings.privacy.notice")
    .toolbarTitleDisplayMode(.inline)
    .accessibilityIdentifier("settings.privacy.notice.content")
  }
}

struct InputAccessibilitySettings: View {
  @AppStorage(AmountInputConvention.preferenceKey)
  private var convention: AmountInputConvention = .vietnamese

  var body: some View {
    List {
      Section {
        Picker("entry.format", selection: $convention) {
          Text("entry.format.vi").tag(AmountInputConvention.vietnamese)
          Text("entry.format.en").tag(AmountInputConvention.english)
        }
        .sensoryFeedback(.selection, trigger: convention)
        .accessibilityIdentifier("entry.format")
      } footer: {
        Text("settings.accessibility.numberHelp")
      }
    }
    .groupedListStyle()
    .modifier(MainPageStyle(title: "settings.accessibility", opensFromPage: true))
  }
}

/// The signed-in account as the server reports it.
nonisolated struct ServerAccountProfile: Decodable {
  struct Method: Decodable {
    let provider: String
  }

  let signInMethods: [Method]

  var methodNames: String {
    signInMethods.map(\.provider.capitalized).joined(separator: ", ")
  }
}

struct AppAccountDetails: View {
  @Environment(AuthModel.self) private var auth: AuthModel?
  @State private var profile: ServerAccountProfile?
  @State private var failed = false
  @State private var confirmingDeletion = false

  var body: some View {
    List {
      Section {
        if let profile {
          LabeledContent("settings.account.signInMethods") {
            Text(verbatim: profile.methodNames)
          }
          .accessibilityIdentifier("settings.account.methods")
        } else if failed {
          Text("settings.account.unavailable")
            .accessibilityIdentifier("settings.account.unavailable")
        } else {
          ProgressView()
        }
      }
      if let auth {
        Section {
          Button("auth.signOut", role: .destructive) {
            PrototypeHaptics.warning()
            Task { await auth.signOut() }
          }
          .accessibilityIdentifier("settings.account.signOut")
        }
        Section {
          Button(role: .destructive) {
            confirmingDeletion = true
          } label: {
            if auth.isDeletingAccount { ProgressView() } else { Text("account.delete") }
          }
          .disabled(auth.isDeletingAccount)
          .accessibilityIdentifier("settings.account.delete")
          .confirmationDialog(
            "account.delete", isPresented: $confirmingDeletion, titleVisibility: .visible
          ) {
            Button("account.delete.confirm", role: .destructive) {
              PrototypeHaptics.warning()
              Task { await auth.deleteAccount() }
            }
            Button("action.cancel", role: .cancel) {}
          } message: {
            Text("account.delete.details")
          }
        }
      }
    }
    .alert(
      "account.delete.failed.title",
      isPresented: Binding(
        get: { auth?.deletionFailure != nil },
        set: { if !$0 { auth?.deletionFailure = nil } })
    ) {
      Button("action.close", role: .cancel) {}
    } message: {
      Text(deletionFailureMessage)
    }
    .groupedListStyle()
    .modifier(CompactDockClearance())
    .navigationTitle("settings.account.title")
    .toolbarTitleDisplayMode(.inline)
    .accessibilityIdentifier("settings.account.details")
    .task { await load() }
  }

  private var deletionFailureMessage: LocalizedStringKey {
    switch auth?.deletionFailure {
    case .wrongAccount: "account.delete.failed.account"
    case .unknown: "account.delete.failed.unknown"
    default: "account.delete.failed"
    }
  }

  private func load() async {
    guard let api = ServerAPIConfiguration.makeClient() else {
      failed = true
      return
    }
    do {
      profile = try await api.decode(ServerAccountProfile.self, method: "GET", path: "v1/me")
    } catch {
      failed = true
    }
  }
}

extension SettingsView {
  var appearanceMenu: some View {
    Menu {
      ForEach(PrototypeAppearance.allCases, id: \.self) { appearance in
        Button {
          store.appearance = appearance
          PrototypeHaptics.selection()
        } label: {
          if store.appearance == appearance {
            Label(LocalizedStringKey(appearance.titleKey), systemImage: "checkmark")
          } else {
            Text(LocalizedStringKey(appearance.titleKey))
          }
        }
        .accessibilityAddTraits(store.appearance == appearance ? .isSelected : [])
        .accessibilityIdentifier("settings.appearance.\(appearance.rawValue)")
      }
    } label: {
      settingsRow("settings.appearance", symbol: "circle.lefthalf.filled") {
        HStack(spacing: 6) {
          Text(LocalizedStringKey(store.appearance.titleKey))
            .modifier(CompactRowText())
          Image(systemName: "chevron.up.chevron.down")
            .font(.caption2.weight(.semibold))
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("settings.appearance.menu")
    .modifier(GroupedRowInsets())
  }

  func deletionRow(_ title: LocalizedStringKey, symbol: String, id: String) -> some View {
    Button {
      unavailableDeletion = true
    } label: {
      settingsRow(title, symbol: symbol, showsDisclosure: true) {
        EmptyView()
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("settings.deletion.\(id)")
    .modifier(GroupedRowInsets())
  }

  func settingsRow<Trailing: View>(
    _ title: LocalizedStringKey, symbol: String, showsDisclosure: Bool = false,
    @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    CompactRow(
      symbol: symbol, symbolColor: PrototypeTheme.secondaryText, showsDisclosure: showsDisclosure
    ) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Metrics.gapRow) {
          Text(title)
          Spacer(minLength: 0)
          trailing().foregroundStyle(PrototypeTheme.secondaryText)
        }
        VStack(alignment: .leading, spacing: Metrics.gapTight) {
          Text(title)
          trailing().foregroundStyle(PrototypeTheme.secondaryText)
        }
      }
    }
  }
}
