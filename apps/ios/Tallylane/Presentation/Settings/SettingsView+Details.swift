import Network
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
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(CompactDockClearance())
    .background(PrototypeTheme.canvas)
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
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(CompactDockClearance())
    .background(PrototypeTheme.canvas)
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
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(MainPageStyle(title: "settings.accessibility"))
  }
}

struct SettingsRowInsets: ViewModifier {
  func body(content: Content) -> some View {
    content.listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
  }
}

struct AppAccountDetails: View {
  @Environment(\.locale) private var locale
  @Environment(AuthModel.self) private var auth: AuthModel?
  @Binding var profile: AppAccountProfile?
  @Binding var offline: Bool

  var body: some View {
    List {
      Section {
        if offline {
          Label {
            Text("settings.account.offline")
          } icon: {
            PrototypeGlyph(symbol: "wifi.slash")
              .frame(width: 14, height: 14)
          }
          .accessibilityIdentifier("settings.account.offline")
        } else {
          LabeledContent(
            "settings.account.name",
            value: profile?.displayName ?? locale.appString("settings.account.empty"))
          LabeledContent(
            "settings.account.email",
            value: profile?.email ?? locale.appString("settings.account.empty")
          )
          .accessibilityIdentifier("settings.account.email")
          LabeledContent("settings.account.signInMethods") {
            if let profile, !profile.methods.isEmpty {
              Text(verbatim: profile.methods.map(\.title).joined(separator: ", "))
            } else {
              Text("settings.account.signedOut")
            }
          }
          .accessibilityIdentifier("settings.account.methods")
        }
      } header: {
        CollectionSectionTitle(title: "settings.account.local")
      }
      if let auth {
        Section {
          Button("auth.signOut", role: .destructive) {
            PrototypeHaptics.warning()
            Task { await auth.signOut() }
          }
          .accessibilityIdentifier("settings.account.signOut")
        }
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(CompactDockClearance())
    .background(PrototypeTheme.canvas)
    .navigationTitle("settings.account.title")
    .toolbarTitleDisplayMode(.inline)
    .accessibilityIdentifier("settings.account.details")
    .task { await watchAccountConnectivity($offline) }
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
    .modifier(SettingsRowInsets())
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
    .modifier(SettingsRowInsets())
  }

  func settingsRow<Trailing: View>(
    _ title: LocalizedStringKey, symbol: String, showsDisclosure: Bool = false,
    @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    CompactRow(
      symbol: symbol, symbolColor: PrototypeTheme.secondaryText, showsDisclosure: showsDisclosure
    ) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          Text(title).font(.subheadline.weight(.medium))
          Spacer(minLength: 0)
          trailing().foregroundStyle(PrototypeTheme.secondaryText)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.subheadline.weight(.medium))
          trailing().foregroundStyle(PrototypeTheme.secondaryText)
        }
      }
    }
  }
}

@MainActor
func watchAccountConnectivity(_ offline: Binding<Bool>) async {
  let monitor = NWPathMonitor()
  defer { monitor.cancel() }
  for await path in monitor {
    offline.wrappedValue = path.status == .unsatisfied
  }
}
