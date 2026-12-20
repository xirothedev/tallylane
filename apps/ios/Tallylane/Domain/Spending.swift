import Foundation

/// An amount already expressed in the currency's minor units.
///
/// This does not parse or round.
struct Money: Equatable {
  enum ValidationError: Error, Equatable {
    case unknownCurrency
  }

  let minorUnits: Int64
  let currencyCode: String

  init(minorUnits: Int64, currencyCode: String) throws {
    guard currencyCode.utf8.count == 3,
      currencyCode.utf8.allSatisfy({ (65...90).contains($0) }),
      Locale.Currency.isoCurrencies.contains(where: { $0.identifier == currencyCode })
    else { throw ValidationError.unknownCurrency }
    self.minorUnits = minorUnits
    self.currencyCode = currencyCode
  }
}

/// Calculates only established expenses; callers supply the intended date range.
enum Spending {
  enum Direction { case inflow, outflow }
  enum Meaning { case expense, income, internalTransfer, refund, unknown }
  enum CalculationError: Error, Equatable { case negativeExpense, overflow }

  struct Entry {
    let amount: Money
    let direction: Direction
    let meaning: Meaning
    let amountConfirmed: Bool
    let directionConfirmed: Bool
    let meaningConfirmed: Bool
    var category: String?
  }

  static func total(_ entries: [Entry]) throws -> [String: Int64] {
    var totals: [String: Int64] = [:]
    for entry in entries {
      guard entry.amountConfirmed, entry.directionConfirmed, entry.meaningConfirmed,
        entry.direction == .outflow, entry.meaning == .expense
      else { continue }
      guard entry.amount.minorUnits >= 0 else { throw CalculationError.negativeExpense }
      let code = entry.amount.currencyCode
      let (sum, overflow) = (totals[code] ?? 0).addingReportingOverflow(entry.amount.minorUnits)
      guard !overflow else { throw CalculationError.overflow }
      totals[code] = sum
    }
    return totals
  }
}
