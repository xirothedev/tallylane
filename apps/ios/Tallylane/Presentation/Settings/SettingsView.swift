import Network
import SwiftUI
import TallylanePrototype

struct SettingsView: View {
  @Environment(PrototypeStore.self) var store
  @Environment(LocalDiagnostics.self) private var diagnostics
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.appLanguage) private var language
  @State var unavailableDeletion = false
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
        .modifier(GroupedRowInsets())
        NavigationLink {
          SyncStatusView()
        } label: {
          settingsRow(
            "navigation.sync", symbol: "arrow.trianglehead.clockwise", showsDisclosure: true
          ) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.sync")
        .modifier(GroupedRowInsets())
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
        .modifier(GroupedRowInsets())
        appearanceMenu
        NavigationLink {
          LanguageSettingsView()
        } label: {
          settingsRow("settings.language", symbol: "globe", showsDisclosure: true) {
            Text(language.wrappedValue.settingsTitle).modifier(CompactRowText())
          }
        }
        .accessibilityIdentifier("settings.language")
        .modifier(GroupedRowInsets())
        NavigationLink {
          InputAccessibilitySettings()
        } label: {
          settingsRow("settings.accessibility", symbol: "accessibility", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.accessibility")
        .modifier(GroupedRowInsets())
        NavigationLink {
          ShortcutSetupView()
        } label: {
          settingsRow("shortcuts.setup.title", symbol: "square.stack", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.shortcuts.setup")
        .modifier(GroupedRowInsets())
        NavigationLink {
          CloudAISettingsView()
        } label: {
          settingsRow("settings.cloud.title", symbol: "cloud", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.cloud")
        .modifier(GroupedRowInsets())
        NavigationLink {
          SepaySettingsView()
        } label: {
          settingsRow("settings.sepay.title", symbol: "building.columns", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.sepay")
        .modifier(GroupedRowInsets())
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
        .modifier(GroupedRowInsets())
        Button {
          confirmingHistory = true
        } label: {
          settingsRow("settings.deletion.history", symbol: "text.bubble") {
            EmptyView()
          }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.deletion.history")
        .modifier(GroupedRowInsets())
        #if DEBUG
          deletionRow("settings.deletion.memory", symbol: "archivebox", id: "memory")
        #endif
        Button {
          confirmingPersonalWork = true
        } label: {
          settingsRow("personal.deleteAll", symbol: "doc.on.doc") { EmptyView() }
        }
        .buttonStyle(.plain)
        .modifier(GroupedRowInsets())
        NavigationLink {
          PendingCapturesView()
        } label: {
          settingsRow("captures.title", symbol: "tray.and.arrow.down", showsDisclosure: true) {
            EmptyView()
          }
        }
        .accessibilityIdentifier("settings.captures")
        .modifier(GroupedRowInsets())
      } header: {
        Text("settings.privacy")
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
    .groupedListStyle()
    .navigationLinkIndicatorVisibility(.hidden)
    .accessibilityIdentifier("settings.content")
    .modifier(MainPageStyle(title: "navigation.settings", opensFromPage: true))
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
}
