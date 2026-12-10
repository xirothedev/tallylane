import Foundation

/// Turns one forwarded notification into a stored pending capture, or refuses it.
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
    if NotificationInput.containsSensitiveCode(
      [cleanTitle, cleanSubtitle ?? "", cleanBody].joined(separator: " "))
    {
      return .sensitive
    }
    return .stored(
      PendingCapture(
        id: UUID(), receivedAt: forwarded.receivedAt, channel: forwarded.channel,
        bank: forwarded.bank,
        bundleIdentifier: forwarded.bundleIdentifier.map(NotificationPayload.cleanText),
        appName: forwarded.appName.map(NotificationPayload.cleanText), title: cleanTitle,
        subtitle: cleanSubtitle, body: cleanBody,
        sender: forwarded.sender.map(NotificationPayload.cleanText),
        recipients: forwarded.recipients.map(NotificationPayload.cleanText)))
  }

  /// Stores the capture. A sensitive code is never written.
  static func handle(_ forwarded: Forwarded, in base: URL) async throws -> Outcome {
    let outcome = capture(forwarded)
    if case .stored(let capture) = outcome {
      try await PendingCaptureStore.shared.append(capture, in: base)
    }
    return outcome
  }
}
