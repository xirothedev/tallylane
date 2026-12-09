import Foundation

extension NotificationInput {
  /// One reading of a payment from one source, used to tell two sightings apart.
  struct Sighting: Equatable {
    let source: Source
    let amount: Money
    let direction: Spending.Direction
    let occurredAt: Date
    let balance: Money?
    let payee: String?
  }

  enum SightingMatch: Equatable {
    /// The same payment seen twice, from one app or two.
    case samePayment
    /// The two legs of a transfer between the person's own accounts.
    case ownTransfer
    /// Same amount and direction, but far enough apart to need a decision.
    case possible
    case distinct
  }

  /// Two sightings of one payment arrive within this long of each other.
  /// Values follow 6pm (Apache-2.0, capture/duplicate.ts, capture/own-transfer.ts).
  static let duplicateWindow: TimeInterval = 3 * 60
  /// A notice of a payment can reach the phone late.
  static let noticeLateWindow: TimeInterval = 15 * 60
  /// The two legs of an own transfer arrive this close.
  static let ownTransferWindow: TimeInterval = 60
  /// A bank fee can make the two figures differ by this share of the larger amount.
  static let feeSlackRatio = 0.01

  static func assessSighting(_ a: Sighting, _ b: Sighting) -> SightingMatch {
    let seconds = abs(a.occurredAt.timeIntervalSince(b.occurredAt))
    if a.direction == b.direction {
      guard amountsAgree(a.amount, b.amount) else { return .distinct }
      if seconds <= duplicateWindow { return .samePayment }
      if seconds <= noticeLateWindow { return .possible }
      return .distinct
    }
    // Opposite directions from two different apps: money moved between the person's own
    // accounts. One app sending both legs is not that evidence.
    if seconds <= ownTransferWindow, a.amount == b.amount, a.source != b.source { return .ownTransfer }
    return .distinct
  }

  static func amountsAgree(_ a: Money, _ b: Money) -> Bool {
    guard a.currencyCode == b.currencyCode else { return false }
    let larger = max(a.minorUnits, b.minorUnits)
    let difference = abs(a.minorUnits - b.minorUnits)
    let slack = Int64((Double(larger) * feeSlackRatio).rounded(.down))
    return difference <= slack
  }
}
