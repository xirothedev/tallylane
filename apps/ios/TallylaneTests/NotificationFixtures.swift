#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane

  /// One place for the drafts and sightings the notification tests need.
  @MainActor
  enum NotificationFixtures {
    static func money(_ minorUnits: Int64, _ currencyCode: String = "VND") throws -> Money {
      try Money(minorUnits: minorUnits, currencyCode: currencyCode)
    }

    static func movement(
      amount: Int64, direction: Spending.Direction, balance: Int64?
    ) throws -> NotificationInput.Movement {
      NotificationInput.Movement(
        amount: try money(amount), direction: direction,
        balance: try balance.map { try money($0) })
    }

    static func reading(
      amount: Int64, direction: Spending.Direction, balance: Int64?,
      occurredAt: DateComponents? = nil, accountHint: String? = nil
    ) throws -> NotificationInput.Reading {
      NotificationInput.Reading(
        movement: try movement(amount: amount, direction: direction, balance: balance),
        occurredAt: occurredAt, accountHint: accountHint)
    }

    static func draft(
      amount: Int64, direction: Spending.Direction, balance: Int64?,
      occurredAt: DateComponents? = nil, accountHint: String? = nil,
      source: NotificationInput.Source = .mbBank
    ) throws -> NotificationInput.Draft {
      NotificationInput.Draft(
        source: source,
        reading: try reading(
          amount: amount, direction: direction, balance: balance, occurredAt: occurredAt,
          accountHint: accountHint),
        counterparty: nil, detail: nil, reference: nil)
    }

    static func sighting(
      amount: Int64, direction: Spending.Direction, balance: Int64? = nil, at date: Date,
      source: NotificationInput.Source = .mbBank
    ) throws -> NotificationInput.Sighting {
      NotificationInput.Sighting(
        source: source,
        movement: try movement(amount: amount, direction: direction, balance: balance),
        occurredAt: date, payee: nil)
    }
  }
#endif
