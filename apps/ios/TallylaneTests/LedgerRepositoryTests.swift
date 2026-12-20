#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class LedgerRepositoryTests: XCTestCase {
    func sample(
      amount: Int64, code: String = "VND", confirmed: Bool = true,
      meaning: LedgerValue.Meaning = .expense, occurredAt: Date = Date(timeIntervalSince1970: 3)
    ) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: code, direction: .outflow,
        meaning: meaning, amountConfirmed: confirmed, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "account-synthetic", accountConfirmed: true,
        sourceID: "manual-synthetic", sourceConfirmed: true,
        occurredAt: occurredAt)
    }

    func temporaryStore() throws -> (URL, URL) {
      #if DEBUG
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (directory.appendingPathComponent("ledger.sqlite"), directory)
      #else
        throw XCTSkip("Synthetic URL repository is unavailable in Release")
      #endif
    }
  }
#endif
