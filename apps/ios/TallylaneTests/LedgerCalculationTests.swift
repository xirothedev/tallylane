#if canImport(Tallylane)
  import XCTest
  @testable import Tallylane

  @MainActor
  final class LedgerCalculationTests: XCTestCase {
    func testCurrencyValidationAndSignedMinorUnits() async throws {
      XCTAssertEqual(try Money(minorUnits: .min, currencyCode: "VND").minorUnits, .min)
      XCTAssertEqual(try Money(minorUnits: .max, currencyCode: "USD").currencyCode, "USD")
      XCTAssertThrowsError(try Money(minorUnits: 1, currencyCode: "usd"))
      XCTAssertThrowsError(try Money(minorUnits: 1, currencyCode: "ZZZ"))
      XCTAssertThrowsError(try Money(minorUnits: 1, currencyCode: "US"))
    }

    func testConfirmedUncategorizedExpenseCountsAndCurrenciesStaySeparate() async throws {
      let records = [
        try entry(100, "VND", category: nil),
        try entry(25, "VND", category: "synthetic"),
        try entry(3, "USD", category: nil),
      ]
      XCTAssertEqual(try Spending.total(records), ["VND": 125, "USD": 3])
    }

    func testTransfersAndUnconfirmedEssentialFieldsAreExcluded() async throws {
      let money = try Money(minorUnits: 20, currencyCode: "VND")
      let records = [
        Spending.Entry(
          amount: money, direction: .outflow, meaning: .internalTransfer,
          amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true),
        Spending.Entry(
          amount: money, direction: .outflow, meaning: .expense,
          amountConfirmed: false, directionConfirmed: true, meaningConfirmed: true),
        Spending.Entry(
          amount: money, direction: .outflow, meaning: .expense,
          amountConfirmed: true, directionConfirmed: false, meaningConfirmed: true),
        Spending.Entry(
          amount: money, direction: .outflow, meaning: .expense,
          amountConfirmed: true, directionConfirmed: true, meaningConfirmed: false),
        Spending.Entry(
          amount: money, direction: .inflow, meaning: .expense,
          amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true),
      ]
      XCTAssertEqual(try Spending.total(records), [:])
    }

    func testInvalidExpenseAndOverflowFailRatherThanProduceTotal() async throws {
      XCTAssertThrowsError(try Spending.total([entry(-1, "VND")])) {
        XCTAssertEqual($0 as? Spending.CalculationError, .negativeExpense)
      }
      XCTAssertThrowsError(try Spending.total([entry(.max, "VND"), entry(1, "VND")])) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
    }

    func testIdenticalExpensesAreNotAutomaticallyDeduplicated() async throws {
      let first = try entry(20, "VND")
      let second = try entry(20, "VND")
      XCTAssertEqual(try Spending.total([first, second]), ["VND": 40])
    }

    private func entry(_ units: Int64, _ code: String, category: String? = nil) throws
      -> Spending.Entry
    {
      Spending.Entry(
        amount: try Money(minorUnits: units, currencyCode: code),
        direction: .outflow, meaning: .expense, amountConfirmed: true,
        directionConfirmed: true, meaningConfirmed: true, category: category)
    }
  }
#endif
