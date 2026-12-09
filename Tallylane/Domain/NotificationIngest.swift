import Foundation

/// Turns a parsed notification into a review draft and routes it against known items.
/// Nothing here confirms a field or records a transaction.
enum NotificationIngest {
  enum Route: Equatable {
    case dropDuplicate
    case review
    case inbox
  }

  /// Amount and direction stay suggested; the sign never establishes a financial meaning.
  static func reviewDraft(_ notification: NotificationInput.Draft) -> TransactionInput.Draft {
    TransactionInput.Draft(
      sign: notification.direction == .inflow ? .plus : .minus,
      amount: .suggested(notification.amount),
      direction: .suggested(notification.direction),
      meaning: .unreviewed,
      category: .unreviewed)
  }

  /// Exact duplicates are dropped, ambiguous possible duplicates go to Inbox, and
  /// everything else continues to review.
  static func route(
    _ incoming: NotificationInput.Draft, against known: [NotificationInput.Draft]
  ) -> Route {
    let verdicts = known.map { NotificationInput.assessDuplicate(incoming, $0) }
    if verdicts.contains(.sameEvent) { return .dropDuplicate }
    if verdicts.contains(.needsReview) { return .inbox }
    return .review
  }
}
