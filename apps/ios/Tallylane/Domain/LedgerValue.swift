import Foundation

/// The confirmed facts of one transaction, used for review and deterministic calculation.
struct LedgerValue: Codable, Equatable {
  enum Direction: String, Codable { case inflow, outflow }
  enum Meaning: String, Codable { case expense, income, internalTransfer, refund, unknown }
  let minorUnits: Int64
  let currencyCode: String
  let direction: Direction
  let meaning: Meaning
  let amountConfirmed: Bool
  let directionConfirmed: Bool
  let meaningConfirmed: Bool
  let category: String?
  let categoryConfirmed: Bool
  let accountID: String?
  let accountConfirmed: Bool
  let sourceID: String?
  let sourceConfirmed: Bool
  let occurredAt: Date
}
