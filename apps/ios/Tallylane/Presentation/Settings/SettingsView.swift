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
          settingsRow("settings.account.title", symbol: "person.crop.circle") {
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
            Label("settings.account.offline", systemImage: "wifi.slash")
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
          settingsRow("settings.notifications", symbol: "bell") { EmptyView() }
        }
        .accessibilityIdentifier("settings.notifications")
        .modifier(SettingsRowInsets())
        appearanceMenu
        NavigationLink {
          LanguageSettingsView()
        } label: {
          settingsRow("settings.language", symbol: "globe") {
            Text(language.wrappedValue.settingsTitle).modifier(CompactRowText())
          }
        }
        .accessibilityIdentifier("settings.language")
        .modifier(SettingsRowInsets())
        NavigationLink {
          InputAccessibilitySettings()
        } label: {
          settingsRow("settings.accessibility", symbol: "accessibility") { EmptyView() }
        }
        .accessibilityIdentifier("settings.accessibility")
        .modifier(SettingsRowInsets())
        NavigationLink {
          ShortcutSetupView()
        } label: {
          settingsRow("shortcuts.setup.title", symbol: "square.stack") { EmptyView() }
        }
        .accessibilityIdentifier("settings.shortcuts.setup")
        .modifier(SettingsRowInsets())
        NavigationLink {
          CloudAISettingsView()
        } label: {
          settingsRow("settings.cloud.title", symbol: "cloud") { EmptyView() }
        }
        .accessibilityIdentifier("settings.cloud")
        .modifier(SettingsRowInsets())
      }
      Section {
        NavigationLink {
          PrivacyNoticeView()
        } label: {
          settingsRow("settings.privacy.notice", symbol: "hand.raised") { EmptyView() }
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
          settingsRow("captures.title", symbol: "tray.and.arrow.down") { EmptyView() }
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
        .accessibilityIdentifier("settings.diagnostics")
      } footer: {
        Text("diagnostics.local")
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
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
          if !(await store.clearPersonalWork()) {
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
      settingsRow(title, symbol: symbol) {
        Image(systemName: "chevron.forward")
          .font(.caption.weight(.semibold))
          .accessibilityHidden(true)
      }
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("settings.deletion.\(id)")
    .modifier(SettingsRowInsets())
  }

  private func settingsRow<Trailing: View>(
    _ title: LocalizedStringKey, symbol: String, @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    CompactRow(symbol: symbol, symbolColor: PrototypeTheme.secondaryText) {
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
