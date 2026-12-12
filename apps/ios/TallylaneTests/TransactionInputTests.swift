#if canImport(Tallylane)
  import XCTest
  @testable import Tallylane

  @MainActor
  final class TransactionInputTests: XCTestCase {
    func testSignProvidesDirectionWithoutConfirmingMeaning() async throws {
      let draft = try TransactionInput.parse("-1.234", currencyCode: "VND", locale: .vietnamese)
      XCTAssertEqual(draft.sign, .minus)
      guard case .suggested(let amount) = draft.amount,
        case .suggested(let direction) = draft.direction,
        case .unreviewed = draft.meaning
      else { return XCTFail("Expected independent unconfirmed fields") }
      XCTAssertEqual(amount.minorUnits, 1_234)
      XCTAssertEqual(direction, .outflow)
    }

    func testPositiveNegativeUnsignedAndZeroRetainSign() async throws {
      let positive = try TransactionInput.parse("+1,234.56", currencyCode: "USD", locale: .english)
      XCTAssertEqual(positive.sign, .plus)
      guard case .suggested(let amount) = positive.amount,
        case .suggested(let direction) = positive.direction
      else { return XCTFail("Missing signed fields") }
      XCTAssertEqual(amount.minorUnits, 123_456)
      XCTAssertEqual(direction, .inflow)
      let unsigned = try TransactionInput.parse(
        "1.234,56", currencyCode: "USD", locale: .vietnamese)
      XCTAssertEqual(unsigned.sign, .unsigned)
      guard case .unreviewed = unsigned.direction, case .unreviewed = unsigned.meaning else {
        return XCTFail("Unsigned direction and meaning must remain unresolved")
      }
      for (input, expectedSign, expectedDirection) in [
        ("+0", TransactionInput.Sign.plus, Spending.Direction.inflow), ("-0", .minus, .outflow),
      ] {
        let zero = try TransactionInput.parse(input, currencyCode: "VND", locale: .vietnamese)
        XCTAssertEqual(zero.sign, expectedSign)
        guard case .suggested(let money) = zero.amount,
          case .suggested(let direction) = zero.direction
        else { return XCTFail("Missing zero sign") }
        XCTAssertEqual(money.minorUnits, 0)
        XCTAssertEqual(direction, expectedDirection)
      }
    }

    func testMalformedSignsAndMagnitudeErrorsRemainTyped() async {
      for text in ["++1", "+-1", "--1", "-+1"] {
        assertError(.signNotAllowed, text, "VND", .vietnamese)
      }
      for text in ["+", "-", "1-2", " -1", "−1", ""] {
        assertError(.malformed, text, "VND", .english)
      }
      assertError(.malformed, "+1,23,456", "USD", .english)
      assertError(.excessivePrecision, "-1,001", "USD", .vietnamese)
      assertError(.unsupportedCurrency, "+1", "EUR", .english)
      assertError(.overflow, "-9.223.372.036.854.775.808", "VND", .vietnamese)
    }

    func testMagnitudeBoundaryDoesNotUseSignedMinimum() async throws {
      for text in ["+9.223.372.036.854.775.807", "-9.223.372.036.854.775.807"] {
        let draft = try TransactionInput.parse(text, currencyCode: "VND", locale: .vietnamese)
        guard case .suggested(let amount) = draft.amount else { return XCTFail("Missing amount") }
        XCTAssertEqual(amount.minorUnits, .max)
      }
    }

    func testReviewFieldsIndependentlyGateUncategorizedExpense() async throws {
      var draft = try TransactionInput.parse("-1.234", currencyCode: "VND", locale: .vietnamese)
      guard case .suggested(let amount) = draft.amount else { return XCTFail("Missing amount") }
      XCTAssertNil(draft.spendingEntry())
      draft.direction = .confirmed(.outflow)
      draft.meaning = .confirmed(.expense)
      XCTAssertNil(draft.spendingEntry(), "Amount remains unconfirmed")
      draft.amount = .confirmed(amount)
      draft.direction = .suggested(.outflow)
      XCTAssertNil(draft.spendingEntry(), "Direction remains unconfirmed")
      draft.direction = .confirmed(.outflow)
      draft.meaning = .suggested(.expense)
      XCTAssertNil(draft.spendingEntry(), "Meaning remains unconfirmed")
      draft.meaning = .confirmed(.expense)
      draft.category = .suggested("synthetic")
      let entry = try XCTUnwrap(draft.spendingEntry())
      XCTAssertNil(entry.category)
      XCTAssertEqual(try Spending.total([entry]), ["VND": 1_234])
      draft.category = .confirmed("synthetic")
      XCTAssertEqual(draft.spendingEntry()?.category, "synthetic")
    }

    func testDirectionAloneDoesNotClassifyTransfersRefundsOrSpending() async throws {
      var draft = try TransactionInput.parse("-20", currencyCode: "VND", locale: .vietnamese)
      guard case .suggested(let amount) = draft.amount else { return XCTFail("Missing amount") }
      draft.amount = .confirmed(amount)
      draft.direction = .confirmed(.outflow)
      XCTAssertNil(draft.spendingEntry())
      for meaning in [Spending.Meaning.internalTransfer, .refund, .income] {
        draft.meaning = .confirmed(meaning)
        XCTAssertEqual(try Spending.total([XCTUnwrap(draft.spendingEntry())]), [:])
      }
      draft.meaning = .confirmed(.unknown)
      XCTAssertNil(draft.spendingEntry())
      draft.meaning = .confirmed(.expense)
      draft.direction = .confirmed(.inflow)
      XCTAssertEqual(try Spending.total([XCTUnwrap(draft.spendingEntry())]), [:])
      XCTAssertEqual(draft.sign, .minus, "Review must not erase original sign provenance")
    }

    private func assertError(
      _ expected: AmountInput.ValidationError, _ input: String, _ code: String,
      _ locale: AmountInput.Locale, file: StaticString = #filePath, line: UInt = #line
    ) {
      XCTAssertThrowsError(
        try TransactionInput.parse(input, currencyCode: code, locale: locale), file: file,
        line: line
      ) {
        XCTAssertEqual($0 as? AmountInput.ValidationError, expected, file: file, line: line)
      }
    }
  }
#endif
