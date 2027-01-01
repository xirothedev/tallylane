import Foundation

/// Locale-aware display text for amounts stored as integer minor units.
///
/// The stored amount is never converted to `Double`.
nonisolated enum MinorUnitText {
  /// Formats `minorUnits` with the currency's own fraction digits, the user's grouping and decimal
  /// separators, and an explicit ISO currency code.
  ///
  /// Dong uses its symbol, as elsewhere in the app.
  static func string(minorUnits: Int64, currencyCode: String, locale: Locale) -> String {
    if currencyCode == "VND" {
      return Decimal(minorUnits).formatted(
        .currency(code: currencyCode).precision(.fractionLength(0)).locale(locale))
    }
    let exponent = fractionDigits(for: currencyCode)
    let decimalText = exactDecimalText(minorUnits, exponent: exponent)
    let formatter = NumberFormatter()
    formatter.locale = locale
    formatter.numberStyle = .decimal
    formatter.minimumFractionDigits = exponent
    formatter.maximumFractionDigits = exponent
    formatter.usesGroupingSeparator = true
    guard let decimal = Decimal(string: decimalText, locale: Locale(identifier: "en_US_POSIX")),
      let rendered = formatter.string(from: NSDecimalNumber(decimal: decimal))
    else { return "\(decimalText) \(currencyCode)" }
    return "\(rendered) \(currencyCode)"
  }

  /// Money in gets a plus and money out a minus.
  ///
  /// An unknown direction gets neither, so it is never read as income.
  static func signed(
    minorUnits: Int64, inflow: Bool?, currencyCode: String, locale: Locale
  ) -> String {
    let value = inflow == false ? -minorUnits : minorUnits
    let text = string(minorUnits: value, currencyCode: currencyCode, locale: locale)
    return inflow == true && minorUnits > 0 ? "+" + text : text
  }

  /// The ISO 4217 minor-unit count Foundation reports for a currency.
  static func fractionDigits(for currencyCode: String) -> Int {
    let formatter = NumberFormatter()
    formatter.numberStyle = .currency
    formatter.currencyCode = currencyCode
    formatter.locale = Locale(identifier: "en_US_POSIX")
    return max(0, min(formatter.maximumFractionDigits, 9))
  }

  /// Exact base-10 text for the stored integer, with no floating-point step.
  private static func exactDecimalText(_ minorUnits: Int64, exponent: Int) -> String {
    let sign = minorUnits < 0 ? "-" : ""
    let digits = String(minorUnits.magnitude)
    guard exponent > 0 else { return sign + digits }
    let padded = String(repeating: "0", count: max(0, exponent + 1 - digits.count)) + digits
    let split = padded.index(padded.endIndex, offsetBy: -exponent)
    return sign + padded[..<split] + "." + padded[split...]
  }
}
