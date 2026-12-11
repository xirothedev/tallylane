#if canImport(Tallylane)
  import XCTest
  import Foundation
  @testable import Tallylane

  @MainActor
  final class AmountInputTests: XCTestCase {
    func testVietnameseGroupedVNDIsExactMinorUnits() async throws {
      let value = try AmountInput.parse("1.234.567", currencyCode: "VND", locale: .vietnamese)
      XCTAssertEqual(value.minorUnits, 1_234_567)
      XCTAssertEqual(value.currencyCode, "VND")
    }

    func testExplicitVietnameseAndEnglishSeparatorsWithUSD() async throws {
      XCTAssertEqual(try parse("1.234,56", "USD", .vietnamese), 123_456)
      XCTAssertEqual(try parse("1,234.56", "USD", .english), 123_456)
      XCTAssertEqual(try parse("12,3", "USD", .vietnamese), 1_230)
      XCTAssertEqual(try parse("12.3", "USD", .english), 1_230)
      XCTAssertEqual(try parse("12", "USD", .english), 1_200)
      XCTAssertEqual(try parse("1,234", "VND", .english), 1_234)
    }

    func testBadGroupingAndMalformedInputsAreRejected() async {
      let cases: [(String, AmountInput.Locale)] = [
        ("1.23.456", .vietnamese), ("1234.567", .vietnamese), ("1..234", .vietnamese),
        ("1,23,456", .english), (",123", .english), ("1,234,", .english),
        ("", .english), (".50", .english), ("12.", .english), ("1.2.3", .english),
        ("12 345", .english), (" 12", .english), ("12\u{00a0}", .english),
        ("１２", .english), ("١٢", .english), ("1💰", .english), ("$1", .english),
        ("1e3", .english), ("1-2", .english), ("−1", .english),
      ]
      for (input, locale) in cases {
        assertError(.malformed, input, "USD", locale)
      }
    }

    func testFractionPrecisionNeverRoundsOrTruncates() async {
      assertError(.excessivePrecision, "1,0", "VND", .vietnamese)
      assertError(.excessivePrecision, "0.00", "VND", .english)
      assertError(.excessivePrecision, "1.001", "USD", .english)
      assertError(.excessivePrecision, "1,230", "USD", .vietnamese)
    }

    func testSignedInputIsRejectedAndZeroIsAccepted() async throws {
      for input in ["+1", "-1", "+0", "-0"] {
        assertError(.signNotAllowed, input, "VND", .vietnamese)
      }
      XCTAssertEqual(try parse("0", "VND", .vietnamese), 0)
      XCTAssertEqual(try parse("0.00", "USD", .english), 0)
    }

    func testInt64BoundariesAreCheckedBeforeArithmetic() async throws {
      XCTAssertEqual(try parse("9.223.372.036.854.775.807", "VND", .vietnamese), .max)
      XCTAssertEqual(try parse("92,233,720,368,547,758.07", "USD", .english), .max)
      assertError(.overflow, "9.223.372.036.854.775.808", "VND", .vietnamese)
      assertError(.overflow, "92,233,720,368,547,758.08", "USD", .english)
      assertError(.overflow, "92233720368547759", "USD", .english)
      XCTAssertEqual(try parse("0000000000000000000000000000001", "VND", .english), 1)
    }

    func testUnsupportedCurrencyDoesNotGuessExponent() async {
      for code in ["EUR", "JPY", "XAU", "ZZZ", "vnd", ""] {
        assertError(.unsupportedCurrency, "1", code, .english)
      }
    }

    func testParsedAmountSurvivesSyntheticRepositoryReopen() async throws {
      #if !DEBUG
        throw XCTSkip("Synthetic URL repository is unavailable in Release")
      #else
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("ledger.sqlite")
        let amount = try AmountInput.parse("1.234,56", currencyCode: "USD", locale: .vietnamese)
        let value = LedgerValue(
          minorUnits: amount.minorUnits, currencyCode: amount.currencyCode,
          direction: .outflow, meaning: .expense, amountConfirmed: true, directionConfirmed: true,
          meaningConfirmed: true, category: nil, categoryConfirmed: false, accountID: nil,
          accountConfirmed: false, sourceID: "synthetic", sourceConfirmed: true,
          occurredAt: Date(timeIntervalSince1970: 0))
        let id = UUID()
        do { try LedgerRepository(url: url).create(id: id, value: value) }
        let reopened = try LedgerRepository(url: url)
        XCTAssertEqual(try reopened.current(id: id)?.value, value)
        XCTAssertEqual(try reopened.totals(), ["USD": 123_456])
      #endif
    }

    private func parse(_ input: String, _ code: String, _ locale: AmountInput.Locale) throws
      -> Int64
    {
      try AmountInput.parse(input, currencyCode: code, locale: locale).minorUnits
    }

    private func assertError(
      _ expected: AmountInput.ValidationError, _ input: String, _ code: String,
      _ locale: AmountInput.Locale, file: StaticString = #filePath, line: UInt = #line
    ) {
      XCTAssertThrowsError(
        try AmountInput.parse(input, currencyCode: code, locale: locale), file: file, line: line
      ) {
        XCTAssertEqual($0 as? AmountInput.ValidationError, expected, file: file, line: line)
      }
    }
  }
#endif
