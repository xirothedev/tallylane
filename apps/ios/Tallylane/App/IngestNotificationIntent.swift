import AppIntents
import Foundation

/// Receives a notification forwarded by a user-configured Shortcuts automation.
///
/// It stores the capture for review; it never records a transaction or confirms a field.
struct IngestNotificationIntent: AppIntent {
  static let title: LocalizedStringResource = "intent.capture.title"
  static let description = IntentDescription(
    "intent.capture.description")
  static let openAppWhenRun = false

  @Parameter(title: "intent.capture.field.title") var title: String
  @Parameter(title: "intent.capture.field.subtitle") var subtitle: String?
  @Parameter(title: "intent.capture.field.body") var body: String
  @Parameter(title: "intent.capture.field.received") var receivedAt: Date?
  @Parameter(title: "intent.capture.field.bundle") var bundleIdentifier: String?
  @Parameter(title: "intent.capture.field.app") var appName: String?
  @Parameter(title: "intent.capture.field.sender") var sender: String?
  @Parameter(title: "intent.capture.field.recipients") var recipients: String?
  @Parameter(title: "intent.capture.field.channel", default: NotificationChannel.notification)
  var channel: NotificationChannel
  @Parameter(title: "intent.capture.field.bank", default: NotificationBank.other) var bank:
    NotificationBank

  func perform() async throws -> some IntentResult & ProvidesDialog {
    #if DEBUG
      let base = try PendingCaptureStore.defaultBase()
      let forwarded = NotificationIntake.Forwarded(
        title: title, subtitle: subtitle, body: body, receivedAt: receivedAt ?? Date(),
        bundleIdentifier: bundleIdentifier, appName: appName, sender: sender,
        recipients: recipients, channel: channel.rawValue, bank: bank.rawValue)
      let outcome = try await NotificationIntake.handle(forwarded, in: base)
      switch outcome {
      case .stored:
        return .result(dialog: "intent.capture.saved")
      case .sensitive:
        return .result(dialog: "intent.capture.sensitive")
      }
    #else
      // Keep installed Shortcuts resolvable without accepting financial input in Release.
      return .result(dialog: "intent.capture.unavailable")
    #endif
  }
}

struct TestBankShortcutIntent: AppIntent {
  static let title: LocalizedStringResource = "shortcuts.test.title"
  static let description = IntentDescription("shortcuts.test.summary")
  static let openAppWhenRun = false
  static let lastRunKey = "shortcuts.mb.testedAt"

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let forwarded = NotificationIntake.Forwarded(
      title: "Tallylane", subtitle: nil,
      body: "TK 00xx000 | GD: -42,000VND 12/12/26 09:30 | SD: 0VND | ND: Test",
      receivedAt: Date(), bundleIdentifier: nil, appName: "MB Bank", sender: nil,
      recipients: nil, channel: NotificationChannel.notification.rawValue, bank: "other")
    guard case .stored(let capture) = NotificationIntake.capture(forwarded),
      let parsed = try? NotificationIntake.read(capture), parsed.source == .mbBank,
      parsed.reading.movement.amount.minorUnits == 42_000,
      parsed.reading.movement.direction == .outflow
    else { return .result(dialog: "shortcuts.test.failed") }
    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.lastRunKey)
    return .result(dialog: "shortcuts.test.passed")
  }
}

nonisolated enum NotificationChannel: String, AppEnum {
  case notification
  case message
  case email
  case wallet

  static let typeDisplayRepresentation = TypeDisplayRepresentation(
    name: "intent.capture.field.channel")
  static let caseDisplayRepresentations: [NotificationChannel: DisplayRepresentation] = [
    .notification: "intent.capture.channel.notification",
    .message: "intent.capture.channel.message",
    .email: "intent.capture.channel.email",
    .wallet: "intent.capture.channel.wallet",
  ]
}

nonisolated enum NotificationBank: String, AppEnum {
  case mbBank = "mb"
  case techcombank
  case vietcombank
  case timo
  case momo
  case other

  static let typeDisplayRepresentation = TypeDisplayRepresentation(
    name: "intent.capture.field.bank")
  static let caseDisplayRepresentations: [NotificationBank: DisplayRepresentation] = [
    .mbBank: "MB Bank",
    .techcombank: "Techcombank",
    .vietcombank: "Vietcombank",
    .timo: "Timo",
    .momo: "MoMo",
    .other: "intent.capture.bank.other",
  ]
}

nonisolated struct TallylaneShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    #if DEBUG
      AppShortcut(
        intent: IngestNotificationIntent(),
        phrases: ["Ghi thông báo ngân hàng trong \(.applicationName)"],
        shortTitle: "intent.capture.title",
        systemImageName: "bell.badge")
    #endif
    AppShortcut(
      intent: TestBankShortcutIntent(),
      phrases: ["Kiểm tra thông báo mẫu trong \(.applicationName)"],
      shortTitle: "shortcuts.test.title",
      systemImageName: "checkmark.circle")
  }
}
