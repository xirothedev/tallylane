import Foundation

/// Parses a nonnegative magnitude; transaction direction is a separate field.
enum AmountInput {
  enum Locale { case vietnamese, english }
  enum ValidationError: Error, Equatable {
    case unsupportedCurrency, malformed, signNotAllowed, excessivePrecision, overflow
  }

  static func parse(_ input: String, currencyCode: String, locale: Locale) throws -> Money {
    // ponytail: only VND and USD, upgrade after reviewing versioned ISO 4217 metadata.
    // SIX ISO 4217 list one, published 2026-09-17: VND exponent 0; USD exponent 2.
    let exponent: Int
    switch currencyCode {
    case "VND": exponent = 0
    case "USD": exponent = 2
    default: throw ValidationError.unsupportedCurrency
    }

    let bytes = Array(input.utf8)
    guard !bytes.isEmpty else { throw ValidationError.malformed }
    if bytes[0] == 43 || bytes[0] == 45 { throw ValidationError.signNotAllowed }
    let decimal: UInt8 = locale == .vietnamese ? 44 : 46
    let grouping: UInt8 = locale == .vietnamese ? 46 : 44
    let sections = bytes.split(separator: decimal, omittingEmptySubsequences: false)
    guard (1...2).contains(sections.count), !sections[0].isEmpty else {
      throw ValidationError.malformed
    }
    let groups = sections[0].split(separator: grouping, omittingEmptySubsequences: false)
    guard groups.allSatisfy({ !$0.isEmpty && $0.allSatisfy { (48...57).contains($0) } }) else {
      throw ValidationError.malformed
    }
    if groups.count > 1 {
      guard (1...3).contains(groups[0].count), groups.dropFirst().allSatisfy({ $0.count == 3 })
      else {
        throw ValidationError.malformed
      }
    }
    let fraction: ArraySlice<UInt8> = sections.count == 2 ? sections[1] : []
    if sections.count == 2 {
      guard !fraction.isEmpty, fraction.allSatisfy({ (48...57).contains($0) }) else {
        throw ValidationError.malformed
      }
      guard fraction.count <= exponent else { throw ValidationError.excessivePrecision }
    }

    var result: Int64 = 0
    func appendDigit(_ digit: UInt8) throws {
      let (timesTen, multiplicationOverflow) = result.multipliedReportingOverflow(by: 10)
      guard !multiplicationOverflow else { throw ValidationError.overflow }
      let (sum, additionOverflow) = timesTen.addingReportingOverflow(Int64(digit - 48))
      guard !additionOverflow else { throw ValidationError.overflow }
      result = sum
    }
    for group in groups { for digit in group { try appendDigit(digit) } }
    for digit in fraction { try appendDigit(digit) }
    for _ in 0..<(exponent - fraction.count) { try appendDigit(48) }
    do {
      return try Money(minorUnits: result, currencyCode: currencyCode)
    } catch Money.ValidationError.unknownCurrency {
      throw ValidationError.unsupportedCurrency
    }
  }
}
