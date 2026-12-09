#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylaneDeviceProbe

  @MainActor
  final class ProbeRunInventoryTests: XCTestCase {
    func testEmptyDirectoryHasNoRun() throws {
      XCTAssertNil(try ProbeRunInventory.soleRun(in: []))
    }

    func testOneCanonicalNameIdentifiesOnlyItsRun() throws {
      let id = UUID()
      XCTAssertEqual(try ProbeRunInventory.soleRun(in: ["probe-\(id.uuidString)"]), id)
    }

    func testUnknownMalformedAndMultipleEntriesAreRejected() throws {
      let id = try XCTUnwrap(UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456789"))
      for names in [
        ["other"], ["probe-invalid"], ["probe-\(id.uuidString.lowercased())"],
        ["probe-\(id.uuidString)", "other"],
        ["probe-\(id.uuidString)", "probe-\(UUID().uuidString)"],
      ] {
        XCTAssertThrowsError(try ProbeRunInventory.soleRun(in: names))
      }
    }
  }
#endif
