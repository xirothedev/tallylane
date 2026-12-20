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
  @Binding var profile: AppAccountProfile?
  @Binding var offline: Bool

  var body: some View {
    List {
      Section {
        if offline {
          Label("settings.account.offline", systemImage: "wifi.slash")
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

@MainActor
func watchAccountConnectivity(_ offline: Binding<Bool>) async {
  let monitor = NWPathMonitor()
  defer { monitor.cancel() }
  for await path in monitor {
    offline.wrappedValue = path.status == .unsatisfied
  }
}
