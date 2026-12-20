#if canImport(Tallylane) && DEBUG
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class SyntheticReviewStoreTests: XCTestCase {
    func hex(_ value: LedgerValue) throws -> String {
      try JSONEncoder().encode(value).map { String(format: "%02x", $0) }.joined()
    }

    func value(_ units: Int64) -> LedgerValue {
      LedgerValue(
        minorUnits: units, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "synthetic-account", accountConfirmed: true, sourceID: nil,
        sourceConfirmed: false, occurredAt: Date(timeIntervalSince1970: 0))
    }

    func temporaryStore() throws -> (URL, URL) {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      return (directory.appendingPathComponent("ledger.sqlite"), directory)
    }
  }
#endif
