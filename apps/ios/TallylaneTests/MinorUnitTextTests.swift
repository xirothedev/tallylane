#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class MinorUnitTextTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    func testVietnameseAndEnglishFormattingPreserveExactAmounts() {
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: 123_456, currencyCode: "USD", locale: vietnamese),
        "1.234,56 USD")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: 123_456, currencyCode: "USD", locale: english),
        "1,234.56 USD")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: 400_000, currencyCode: "VND", locale: vietnamese),
        "400.000\u{a0}₫")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: 400_000, currencyCode: "VND", locale: english),
        "₫400,000")
    }

    func testCurrencyFractionDigitsAndBoundaries() {
      XCTAssertEqual(MinorUnitText.fractionDigits(for: "VND"), 0)
      XCTAssertEqual(MinorUnitText.fractionDigits(for: "USD"), 2)
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: 5, currencyCode: "USD", locale: english), "0.05 USD")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: 0, currencyCode: "VND", locale: english), "₫0")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: -123_456, currencyCode: "USD", locale: english),
        "-1,234.56 USD")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: .max, currencyCode: "USD", locale: english),
        "92,233,720,368,547,758.07 USD")
      XCTAssertEqual(
        MinorUnitText.string(minorUnits: .min, currencyCode: "USD", locale: english),
        "-92,233,720,368,547,758.08 USD")
    }

    func testSignedAmountsShowTheDirectionOfTheMoney() {
      XCTAssertEqual(
        MinorUnitText.signed(
          minorUnits: 400_000, inflow: true, currencyCode: "VND", locale: vietnamese),
        "+400.000\u{a0}₫")
      XCTAssertEqual(
        MinorUnitText.signed(
          minorUnits: 400_000, inflow: false, currencyCode: "VND", locale: vietnamese),
        "-400.000\u{a0}₫")
      XCTAssertEqual(
        MinorUnitText.signed(
          minorUnits: 400_000, inflow: nil, currencyCode: "VND", locale: vietnamese),
        "400.000\u{a0}₫")
      XCTAssertEqual(
        MinorUnitText.signed(minorUnits: 0, inflow: true, currencyCode: "VND", locale: vietnamese),
        "0\u{a0}₫")
    }
  }
#endif
