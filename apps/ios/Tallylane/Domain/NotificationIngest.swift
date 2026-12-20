import Foundation

/// Turns a parsed notification into a review draft and routes it against known items.
///
/// Nothing here confirms a field or records a transaction.
enum NotificationIngest {
  enum Route: Equatable {
    case dropDuplicate
    case review
    case inbox
  }

  /// What happened to one raw capture.
  enum Outcome: Equatable {
    case recorded(NotificationInput.Draft)
    case sensitive
    case review
  }

  /// Parses raw capture text.
  ///
  /// Unrecognized text is kept for review, never dropped.
  static func consume(
    title: String = "", body: String, source: NotificationInput.Source
  ) -> Outcome {
    do {
      return .recorded(try NotificationInput.parse(title: title, body: body, source: source))
    } catch NotificationInput.ParseError.sensitiveCode {
      return .sensitive
    } catch {
      return .review
    }
  }

  /// Amount and direction stay suggested; the sign never establishes a financial meaning.
  static func reviewDraft(_ notification: NotificationInput.Draft) -> TransactionInput.Draft {
    TransactionInput.Draft(
      sign: notification.reading.movement.direction == .inflow ? .plus : .minus,
      amount: .suggested(notification.reading.movement.amount),
      direction: .suggested(notification.reading.movement.direction),
      meaning: .unreviewed,
      category: .unreviewed)
  }

  /// Exact comparison of drafts.
  ///
  /// A possible duplicate goes to Inbox, never to an automatic merge.
  static func route(
    _ incoming: NotificationInput.Draft, against known: [NotificationInput.Draft]
  ) -> Route {
    let matches = known.map { incoming.isDuplicate(of: $0) }
    if matches.contains(.same) { return .dropDuplicate }
    if matches.contains(.possible) { return .inbox }
    return .review
  }

  /// Exact comparison first, then the time-window comparison for drafts whose messages both printed
  /// a full date.
  ///
  /// A windowed match is a heuristic, so it still only sends a possible duplicate to Inbox unless
  /// amount, direction, balance, and window agree.
  static func route(
    _ incoming: NotificationInput.Draft, against known: [NotificationInput.Draft],
    timeZone: TimeZone
  ) -> Route {
    let exact = route(incoming, against: known)
    if exact != .review { return exact }
    guard let incomingDate = incoming.printedDate(in: timeZone) else { return .review }
    var matches: [NotificationInput.Match] = []
    for other in known {
      guard let otherDate = other.printedDate(in: timeZone) else { continue }
      matches.append(
        NotificationInput.assessSighting(
          NotificationInput.Sighting(
            source: incoming.source, movement: incoming.reading.movement,
            occurredAt: incomingDate, payee: incoming.counterparty,
            accountHint: incoming.reading.accountHint),
          NotificationInput.Sighting(
            source: other.source, movement: other.reading.movement, occurredAt: otherDate,
            payee: other.counterparty, accountHint: other.reading.accountHint)))
    }
    if matches.contains(.same) { return .dropDuplicate }
    if matches.contains(.possible) || matches.contains(.ownTransfer) { return .inbox }
    return .review
  }

  /// Windowed comparison for sightings that carry an absolute time.
  static func route(
    _ incoming: NotificationInput.Sighting, against known: [NotificationInput.Sighting]
  ) -> Route {
    let matches = known.map { NotificationInput.assessSighting(incoming, $0) }
    if matches.contains(.same) { return .dropDuplicate }
    if matches.contains(.possible) || matches.contains(.ownTransfer) { return .inbox }
    return .review
  }
}
