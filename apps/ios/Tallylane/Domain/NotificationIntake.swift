import Foundation

/// Turns one forwarded notification into a stored pending capture, or refuses it.
///
/// The capture is raw evidence: parsing and confirmation happen during review.
enum NotificationIntake {
  /// One notification as the Shortcuts action supplies it.
  struct Forwarded: Equatable {
    let title: String
    let subtitle: String?
    let body: String
    let receivedAt: Date
    let bundleIdentifier: String?
    let appName: String?
    let sender: String?
    let recipients: String?
    let channel: String
    let bank: String
  }

  enum Outcome: Equatable {
    case stored(PendingCapture)
    case sensitive
  }

  static func capture(_ forwarded: Forwarded) -> Outcome {
    let cleanTitle = NotificationPayload.cleanText(forwarded.title)
    let cleanSubtitle = forwarded.subtitle.map(NotificationPayload.cleanText)
    let cleanBody = NotificationPayload.cleanText(forwarded.body)
    let bundle = forwarded.bundleIdentifier.map(NotificationPayload.cleanText)
    let app = forwarded.appName.map(NotificationPayload.cleanText)
    if NotificationInput.containsSensitiveCode(
      [cleanTitle, cleanSubtitle ?? "", cleanBody].joined(separator: " "))
    {
      return .sensitive
    }
    return .stored(
      PendingCapture(
        id: UUID(), receivedAt: forwarded.receivedAt, channel: forwarded.channel,
        bank: bankHint(forwarded.bank, bundle: bundle, app: app),
        bundleIdentifier: bundle,
        appName: app, title: cleanTitle,
        subtitle: cleanSubtitle, body: cleanBody,
        sender: forwarded.sender.map(NotificationPayload.cleanText),
        recipients: forwarded.recipients.map(NotificationPayload.cleanText)))
  }

  static func read(_ capture: PendingCapture) throws -> NotificationInput.Draft {
    let bank = bankHint(capture.bank, bundle: capture.bundleIdentifier, app: capture.appName)
    let source: NotificationInput.Source =
      bank == "techcombank" ? .tcb : NotificationInput.Source(rawValue: bank) ?? .other
    return try NotificationInput.parse(
      title: capture.title, subtitle: capture.subtitle, body: capture.body, source: source)
  }

  private static func bankHint(_ preset: String, bundle: String?, app: String?) -> String {
    let bundle = bundle?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    if bundle == "com.mbmobile" { return "mb" }
    guard preset == "other", bundle.isEmpty else { return preset }
    // The MB pilot delivered this display name and no bundle identifier.
    switch app.map(NotificationInput.normalize)?.lowercased() {
    case "mb bank", "mbbank", "com.mbmobile": return "mb"
    default: return preset
    }
  }

  /// Stores the capture.
  ///
  /// A sensitive code is never written.
  static func handle(_ forwarded: Forwarded, in base: URL) async throws -> Outcome {
    let outcome = capture(forwarded)
    if case .stored(let capture) = outcome {
      try await PendingCaptureStore.shared.append(capture, in: base)
    }
    return outcome
  }
}
