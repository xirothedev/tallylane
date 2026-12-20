import Foundation

extension NotificationInput {
  /// One reading of a payment with an absolute time, used to tell two sightings apart.
  struct Sighting: Equatable {
    let source: Source
    let movement: Movement
    let occurredAt: Date
    let payee: String?
    var accountHint: String?
  }

  /// Two sightings of one payment arrive within this long of each other.
  ///
  /// Values follow 6pm (Apache-2.0, capture/duplicate.ts, capture/own-transfer.ts).
  static let duplicateWindow: TimeInterval = 3 * 60
  /// A notice of a payment can reach the phone late.
  static let noticeLateWindow: TimeInterval = 15 * 60
  /// The two legs of an own transfer arrive this close.
  static let ownTransferWindow: TimeInterval = 60
  /// A bank fee can make the two figures differ by this share of the larger amount.
  static let feeSlackRatio = 0.01

  static func assessSighting(_ first: Sighting, _ second: Sighting) -> Match {
    let seconds = abs(first.occurredAt.timeIntervalSince(second.occurredAt))
    if let lhs = first.movement.balance, let rhs = second.movement.balance, lhs != rhs {
      return .distinct
    }
    // Like the exact comparison: a known account that differs means a different payment.
    if let lhs = first.accountHint, let rhs = second.accountHint, lhs != rhs { return .distinct }
    if first.movement.direction == second.movement.direction {
      guard amountsAgree(first.movement.amount, second.movement.amount) else { return .distinct }
      if seconds <= duplicateWindow {
        // An equal balance from both messages confirms one event. Without it the
        // window is only a hint, so the item goes to review instead of being dropped.
        if let lhs = first.movement.balance, let rhs = second.movement.balance, lhs == rhs {
          return .same
        }
        return .possible
      }
      if seconds <= noticeLateWindow { return .possible }
      return .distinct
    }
    // Opposite directions from two different apps: money moved between the person's own
    // accounts. One app sending both legs is not that evidence.
    if seconds <= ownTransferWindow, first.movement.amount == second.movement.amount,
      first.source != second.source
    {
      return .ownTransfer
    }
    return .distinct
  }

  static func amountsAgree(_ first: Money, _ second: Money) -> Bool {
    guard first.currencyCode == second.currencyCode else { return false }
    let (difference, overflow) = first.minorUnits.subtractingReportingOverflow(second.minorUnits)
    // A true difference beyond Int64 can never fit the fee slack.
    guard !overflow else { return false }
    let larger = max(first.minorUnits.magnitude, second.minorUnits.magnitude)
    let slack = UInt64((Double(larger) * feeSlackRatio).rounded(.down))
    return difference.magnitude <= slack
  }
}
