import Foundation

extension NotificationInput {
  /// One reading of a payment with an absolute time, used to tell two sightings apart.
  struct Sighting: Equatable {
    let source: Source
    let movement: Movement
    let occurredAt: Date
    let payee: String?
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

  static func assessSighting(_ a: Sighting, _ b: Sighting) -> Match {
    let seconds = abs(a.occurredAt.timeIntervalSince(b.occurredAt))
    if let lhs = a.movement.balance, let rhs = b.movement.balance, lhs != rhs { return .distinct }
    if a.movement.direction == b.movement.direction {
      guard amountsAgree(a.movement.amount, b.movement.amount) else { return .distinct }
      if seconds <= duplicateWindow { return .same }
      if seconds <= noticeLateWindow { return .possible }
      return .distinct
    }
    // Opposite directions from two different apps: money moved between the person's own
    // accounts. One app sending both legs is not that evidence.
    if seconds <= ownTransferWindow, a.movement.amount == b.movement.amount,
      a.source != b.source
    {
      return .ownTransfer
    }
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
