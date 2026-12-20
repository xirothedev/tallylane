import Network
import SwiftUI
import TallylanePrototype

struct SettingsView: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(LocalDiagnostics.self) private var diagnostics
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.appLanguage) private var language
  @State private var unavailableDeletion = false
  @State private var confirmingHistory = false
  @State private var confirmingPersonalWork = false
  @State private var personalFailure: String?
  @State private var profile: AppAccountProfile?
  @State private var offline = false

  var body: some View {
    List {
      Section {
        NavigationLink {
          AppAccountDetails(profile: $profile, offline: $offline)
        } label: {
          settingsRow(
            "settings.account.title", symbol: "person.crop.circle", showsDisclosure: true
          ) {
            if let profile, !offline {
              Text(verbatim: profile.displayName).modifier(CompactRowText())
            } else {
              Text("settings.account.local").modifier(CompactRowText())
            }
          }
        }
        .accessibilityIdentifier("settings.account")
        .disabled(offline)
        .blur(radius: offline ? 5 : 0)
        .accessibilityHidden(offline)
        .overlay {
          if offline {
            Label {
              Text("settings.account.offline")
            } icon: {
              PrototypeGlyph(symbol: "wifi.slash")
                .frame(width: 14, height: 14)
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PrototypeTheme.raised, in: Capsule())
            .accessibilityIdentifier("settings.account.offline")
          }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: offline)
        .modifier(SettingsRowInsets())
        settingsRow("navigation.sync", symbol: AppDestination.sync.symbol) {
          Text("settings.sync.local").modifier(CompactRowText())
        }
        .accessibilityIdentifier("settings.sync")
        .modifier(SettingsRowInsets())
      }
      Section {
        NavigationLink {
          NotificationSettingsView()
        } label: {
          settingsRow("settings.notifications", symbol: "bell", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.notifications")
        .modifier(SettingsRowInsets())
        appearanceMenu
        NavigationLink {
          LanguageSettingsView()
        } label: {
          settingsRow("settings.language", symbol: "globe", showsDisclosure: true) {
            Text(language.wrappedValue.settingsTitle).modifier(CompactRowText())
          }
        }
        .accessibilityIdentifier("settings.language")
        .modifier(SettingsRowInsets())
        NavigationLink {
          InputAccessibilitySettings()
        } label: {
          settingsRow("settings.accessibility", symbol: "accessibility", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.accessibility")
        .modifier(SettingsRowInsets())
        NavigationLink {
          ShortcutSetupView()
        } label: {
          settingsRow("shortcuts.setup.title", symbol: "square.stack", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.shortcuts.setup")
        .modifier(SettingsRowInsets())
        NavigationLink {
          CloudAISettingsView()
        } label: {
          settingsRow("settings.cloud.title", symbol: "cloud", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.cloud")
        .modifier(SettingsRowInsets())
      }
      Section {
        NavigationLink {
          PrivacyNoticeView()
        } label: {
          settingsRow("settings.privacy.notice", symbol: "hand.raised", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.privacy.notice")
        .modifier(SettingsRowInsets())
        Button {
          confirmingHistory = true
        } label: {
          settingsRow("settings.deletion.history", symbol: "text.bubble") {
            EmptyView()
          }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.deletion.history")
        .modifier(SettingsRowInsets())
        #if DEBUG
          deletionRow("settings.deletion.memory", symbol: "archivebox", id: "memory")
        #endif
        Button {
          confirmingPersonalWork = true
        } label: {
          settingsRow("personal.deleteAll", symbol: "doc.on.doc") { EmptyView() }
        }
        .buttonStyle(.plain)
        .modifier(SettingsRowInsets())
        NavigationLink {
          PendingCapturesView()
        } label: {
          settingsRow("captures.title", symbol: "tray.and.arrow.down", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.captures")
        .modifier(SettingsRowInsets())
      } header: {
        CollectionSectionTitle(title: "settings.privacy")
      }
      Section {
        Toggle(
          "diagnostics.title",
          isOn: Binding(get: { diagnostics.isEnabled }, set: diagnostics.setEnabled)
        )
        .sensoryFeedback(.selection, trigger: diagnostics.isEnabled)
        .accessibilityIdentifier("settings.diagnostics")
      } footer: {
        Text("diagnostics.local")
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .navigationLinkIndicatorVisibility(.hidden)
    .accessibilityIdentifier("settings.content")
    .modifier(MainPageStyle(title: "navigation.settings"))
    .task {
      profile = AppAccountProfileCache.forSettings().load()
      #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-prototype-account-offline") {
          offline = true
          return
        }
      #endif
      await watchAccountConnectivity($offline)
    }
    .confirmationDialog(
      "settings.history.confirm", isPresented: $confirmingHistory, titleVisibility: .visible
    ) {
      Button("settings.history.clear", role: .destructive) {
        store.clearMainChatHistory()
        PrototypeHaptics.warning()
        diagnostics.record(.mainHistoryCleared)
      }
      .accessibilityIdentifier("settings.history.clear")
      Button("action.cancel", role: .cancel) {}
    } message: {
      Text("settings.history.scope")
    }
    .confirmationDialog(
      "personal.deleteAll", isPresented: $confirmingPersonalWork, titleVisibility: .visible
    ) {
      Button("personal.deleteAll", role: .destructive) {
        Task {
          if await store.clearPersonalWork() {
            PrototypeHaptics.warning()
          } else {
            PrototypeHaptics.error()
            personalFailure = store.personalWorkFailureMessage
          }
        }
      }
      Button("action.cancel", role: .cancel) {}
    } message: {
      Text("personal.deleteAll.details")
    }
    .personalWorkFailureAlert($personalFailure)
    .confirmationDialog(
      "settings.deletion.unavailable", isPresented: $unavailableDeletion, titleVisibility: .visible
    ) {
      Button("action.close", role: .cancel) {}
    } message: {
      Text("settings.deletion.unavailable.body")
    }
  }

  private var appearanceMenu: some View {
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

  private func deletionRow(_ title: LocalizedStringKey, symbol: String, id: String) -> some View {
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

  private func settingsRow<Trailing: View>(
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

extension AppLanguage {
  fileprivate var settingsTitle: LocalizedStringKey {
    switch self {
    case .system: "settings.language.system"
    case .vietnamese: "settings.language.vi"
    case .english: "settings.language.en"
    }
  }
}

private struct LanguageSettingsView: View {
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

private struct InputAccessibilitySettings: View {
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

private struct SettingsRowInsets: ViewModifier {
  func body(content: Content) -> some View {
    content.listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
  }
}

private struct AppAccountDetails: View {
  @Environment(\.locale) private var locale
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
private func watchAccountConnectivity(_ offline: Binding<Bool>) async {
  let monitor = NWPathMonitor()
  defer { monitor.cancel() }
  for await path in monitor {
    offline.wrappedValue = path.status == .unsatisfied
  }
}
