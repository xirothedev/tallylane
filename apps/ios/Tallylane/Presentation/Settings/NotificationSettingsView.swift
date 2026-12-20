import SwiftUI
import UIKit
import UserNotifications

enum NotificationPreference {
  static let enabled = "notifications.enabled"
  static let urgentInbox = "notifications.urgentInbox"
  static let drafts = "notifications.drafts"
  static let automations = "notifications.automations"
  static let scheduled = "notifications.scheduled"
  static let startMinute = "notifications.startMinute"
  static let endMinute = "notifications.endMinute"
}

struct NotificationSettingsView: View {
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage(NotificationPreference.enabled) private var enabled = true
  @AppStorage(NotificationPreference.urgentInbox) private var urgentInbox = true
  @AppStorage(NotificationPreference.drafts) private var drafts = true
  @AppStorage(NotificationPreference.automations) private var automations = true
  @AppStorage(NotificationPreference.scheduled) private var scheduled = false
  @AppStorage(NotificationPreference.startMinute) private var startMinute = 22 * 60
  @AppStorage(NotificationPreference.endMinute) private var endMinute = 7 * 60
  @State private var authorization: UNAuthorizationStatus = .notDetermined
  @State private var requesting = false

  var body: some View {
    List {
      Section {
        Toggle("settings.notifications.allow", isOn: deviceNotifications)
          .disabled(requesting)
          .sensoryFeedback(.selection, trigger: enabled)
          .accessibilityIdentifier("settings.notifications.allow")
        if authorization == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
          Button("settings.notifications.system") { openURL(url) }
        }
        Toggle("settings.notifications.schedule", isOn: $scheduled)
          .sensoryFeedback(.selection, trigger: scheduled)
          .accessibilityIdentifier("settings.notifications.schedule")
        if scheduled {
          DatePicker(
            "settings.notifications.quietStart", selection: timeBinding($startMinute),
            displayedComponents: .hourAndMinute)
          DatePicker(
            "settings.notifications.quietEnd", selection: timeBinding($endMinute),
            displayedComponents: .hourAndMinute)
        }
      }
      Section {
        preferenceToggle(
          "settings.notifications.drafts", detail: "settings.notifications.drafts.body",
          value: $drafts, id: "drafts")
        preferenceToggle(
          "settings.notifications.urgent", detail: "settings.notifications.urgent.body",
          value: $urgentInbox, id: "urgent")
        preferenceToggle(
          "settings.notifications.automations", detail: "settings.notifications.automations.body",
          value: $automations, id: "automations")
      } header: {
        CollectionSectionTitle(title: "settings.notifications.categories")
      } footer: {
        Text("settings.notifications.deliveryStatus")
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(CompactDockClearance())
    .background(PrototypeTheme.canvas)
    .navigationTitle("settings.notifications")
    .navigationBarTitleDisplayMode(.inline)
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      await refreshAuthorization()
    }
    .accessibilityIdentifier("settings.notifications.content")
  }

  private func preferenceToggle(
    _ title: LocalizedStringKey, detail: LocalizedStringKey, value: Binding<Bool>, id: String
  ) -> some View {
    Toggle(isOn: value) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title)
        Text(detail).font(.footnote).foregroundStyle(PrototypeTheme.secondaryText)
      }
      .padding(.vertical, 3)
    }
    .sensoryFeedback(.selection, trigger: value.wrappedValue)
    .accessibilityIdentifier("settings.notifications.\(id)")
  }

  private var deviceNotifications: Binding<Bool> {
    Binding(
      get: { enabled && [.authorized, .provisional, .ephemeral].contains(authorization) },
      set: { next in
        if !next {
          enabled = false
        } else if authorization == .notDetermined {
          requesting = true
          Task {
            enabled =
              (try? await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge])) == true
            await refreshAuthorization()
            requesting = false
          }
        } else if authorization == .denied {
          if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } else {
          enabled = true
        }
      })
  }

  private func refreshAuthorization() async {
    authorization = await UNUserNotificationCenter.current().notificationSettings()
      .authorizationStatus
  }

  private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
    Binding(
      get: {
        let calendar = Calendar.current
        let now = Date.now
        return calendar.date(
          bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60,
          second: 0, of: now) ?? now
      },
      set: { date in
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        minutes.wrappedValue = (components.hour ?? 0) * 60 + (components.minute ?? 0)
      })
  }
}
