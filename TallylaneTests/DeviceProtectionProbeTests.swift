#if DEBUG && DEVICE_PROTECTION_PROBE && canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  /// Explicitly enabled only for an interactive physical-device investigation.
  @MainActor
  final class DeviceProtectionProbeTests: XCTestCase {
    func testPrepareSyntheticProtectedFiles() throws {
      let manager = FileManager.default
      let support = try LedgerStorage.applicationSupportRoot()
      let probeName = "TallylaneDeviceProbe-\(UUID().uuidString)"
      let root = support.appendingPathComponent(probeName, isDirectory: true)
      try manager.createDirectory(at: root, withIntermediateDirectories: false)

      let id = UUID()
      let value = LedgerValue(
        minorUnits: 123, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "account-synthetic", accountConfirmed: true,
        sourceID: "manual-synthetic", sourceConfirmed: true,
        occurredAt: Date(timeIntervalSince1970: 3))
      do {
        let store = try LedgerStorage.openSynthetic(in: root)
        try store.create(id: id, value: value)
        XCTAssertEqual(try store.current(id: id)?.value, value)
      }
      let reopened = try LedgerStorage.openSynthetic(in: root)
      XCTAssertEqual(try reopened.current(id: id)?.value, value)

      let control = root.appendingPathComponent("synthetic-complete-control.txt")
      try Data("synthetic-control".utf8).write(to: control)
      try manager.setAttributes(
        [.protectionKey: FileProtectionType.complete], ofItemAtPath: control.path)
      let attributes = try manager.attributesOfItem(atPath: control.path)
      XCTAssertEqual(attributes[.protectionKey] as? String, FileProtectionType.complete.rawValue)
      print("[DEVICE-PROBE] Library/Application Support/\(probeName)")
    }
  }
#endif
