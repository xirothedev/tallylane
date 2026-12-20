import Foundation

extension NotificationInput {
  /// The money a capture states, before any review.
  struct Movement: Equatable {
    let amount: Money
    let direction: Spending.Direction
    let balance: Money?
  }

  /// What one capture establishes, separate from the text around it.
  struct Reading: Equatable {
    let movement: Movement
    let occurredAt: DateComponents?
    let accountHint: String?
  }

  /// A parsed capture.
  ///
  /// Amount and direction are only what the message said.
  struct Draft: Equatable {
    let source: Source
    let reading: Reading
    let counterparty: String?
    let detail: String?
    let reference: String?
  }

  /// How two readings relate.
  ///
  /// One type for exact and windowed comparison.
  enum Match: Equatable {
    case same
    case ownTransfer
    case possible
    case distinct
  }
}

extension NotificationInput.Draft {
  /// The absolute time the message printed, when it printed a full date.
  func printedDate(in timeZone: TimeZone) -> Date? {
    guard let components = reading.occurredAt, let year = components.year else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.date(
      from: DateComponents(
        year: year, month: components.month, day: components.day, hour: components.hour,
        minute: components.minute))
  }

  /// Compares two drafts, possibly from different sources such as an in-app notification and an SMS
  /// alert.
  ///
  /// Fields present on both sides must agree; an equal balance confirms the same event; without one
  /// the result stays ambiguous.
  func isDuplicate(of other: NotificationInput.Draft) -> NotificationInput.Match {
    guard reading.movement.amount == other.reading.movement.amount,
      reading.movement.direction == other.reading.movement.direction
    else { return .distinct }
    if let lhs = reading.accountHint, let rhs = other.reading.accountHint, lhs != rhs {
      return .distinct
    }
    if let lhs = reading.movement.balance, let rhs = other.reading.movement.balance, lhs != rhs {
      return .distinct
    }
    if let lhs = reading.occurredAt, let rhs = other.reading.occurredAt,
      !sharedTimeFieldsAgree(lhs, rhs)
    {
      return .distinct
    }
    if reading.movement.balance != nil, other.reading.movement.balance != nil { return .same }
    return .possible
  }

  /// Compares only the time fields both messages printed.
  ///
  /// A field one message omits is unknown, not a disagreement.
  private func sharedTimeFieldsAgree(_ lhs: DateComponents, _ rhs: DateComponents) -> Bool {
    let pairs = [
      (lhs.year, rhs.year), (lhs.month, rhs.month), (lhs.day, rhs.day),
      (lhs.hour, rhs.hour), (lhs.minute, rhs.minute), (lhs.second, rhs.second),
    ]
    return pairs.allSatisfy { left, right in
      guard let left, let right else { return true }
      return left == right
    }
  }
}
