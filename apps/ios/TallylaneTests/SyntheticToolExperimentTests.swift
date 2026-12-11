#if canImport(Tallylane) && DEBUG
  import XCTest
  @testable import Tallylane

  final class SyntheticToolExperimentTests: XCTestCase {
    func testBrokerDeniesWithoutGrantAndRecordsNothing() async {
      let broker = SyntheticToolBroker(grants: [])
      do {
        _ = try await broker.lookup(merchant: "Cà phê")
        XCTFail("must throw without a grant")
      } catch {
        let calls = await broker.calls
        XCTAssertEqual(calls, [])
      }
    }

    func testBrokerRecordsGrantedCalls() async throws {
      let broker = SyntheticToolBroker(grants: ["lookupCategory"])
      let known = try await broker.lookup(merchant: "Cà phê")
      XCTAssertEqual(known, "Cà phê: Ăn uống")
      let unknown = try await broker.lookup(merchant: "Không tồn tại")
      XCTAssertEqual(unknown, "Không có dữ liệu cho Không tồn tại.")
      let calls = await broker.calls
      XCTAssertEqual(calls, ["Cà phê", "Không tồn tại"])
    }
  }
#endif
