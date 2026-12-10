import AppIntents
import Foundation

/// Receives a notification forwarded by a user-configured Shortcuts automation.
/// It stores the capture for review; it never records a transaction or confirms a field.
struct IngestNotificationIntent: AppIntent {
  static let title: LocalizedStringResource = "Ghi thông báo ngân hàng"
  static let description = IntentDescription(
    "Lưu thông báo ngân hàng do automation Shortcuts chuyển tới để xem lại.")
  static let openAppWhenRun = false

  @Parameter(title: "Title") var title: String
  @Parameter(title: "Subtitle") var subtitle: String?
  @Parameter(title: "Body") var body: String
  @Parameter(title: "Received At") var receivedAt: Date?
  @Parameter(title: "Bundle Identifier") var bundleIdentifier: String?
  @Parameter(title: "App Name") var appName: String?
  @Parameter(title: "Sender") var sender: String?
  @Parameter(title: "Recipients") var recipients: String?
  @Parameter(title: "Channel", default: NotificationChannel.notification)
  var channel: NotificationChannel
  @Parameter(title: "Bank", default: NotificationBank.other) var bank: NotificationBank

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let base = try PendingCaptureStore.defaultBase()
    let forwarded = NotificationIntake.Forwarded(
      title: title, subtitle: subtitle, body: body, receivedAt: receivedAt ?? Date(),
      bundleIdentifier: bundleIdentifier, appName: appName, sender: sender,
      recipients: recipients, channel: channel.rawValue, bank: bank.rawValue)
    let outcome = try await NotificationIntake.handle(forwarded, in: base)
    switch outcome {
    case .stored:
      return .result(dialog: "Đã lưu thông báo để xem lại")
    case .sensitive:
      return .result(dialog: "Đã bỏ qua thông báo chứa mã bảo mật")
    }
  }
}

nonisolated enum NotificationChannel: String, AppEnum {
  case notification
  case message
  case email
  case wallet

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Channel")
  static let caseDisplayRepresentations: [NotificationChannel: DisplayRepresentation] = [
    .notification: "Notification",
    .message: "Message",
    .email: "Email",
    .wallet: "Wallet",
  ]
}

nonisolated enum NotificationBank: String, AppEnum {
  case mb
  case techcombank
  case vietcombank
  case timo
  case momo
  case other

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Bank")
  static let caseDisplayRepresentations: [NotificationBank: DisplayRepresentation] = [
    .mb: "MB Bank",
    .techcombank: "Techcombank",
    .vietcombank: "Vietcombank",
    .timo: "Timo",
    .momo: "MoMo",
    .other: "Other",
  ]
}

nonisolated struct TallylaneShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: IngestNotificationIntent(),
      phrases: ["Ghi thông báo ngân hàng trong \(.applicationName)"],
      shortTitle: "Ghi thông báo ngân hàng",
      systemImageName: "bell.badge")
  }
}
