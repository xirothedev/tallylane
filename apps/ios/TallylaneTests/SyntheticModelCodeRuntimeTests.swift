#if DEBUG && os(macOS)
  import Foundation
  import XCTest

  @testable import TallylanePrototype

  final class SyntheticModelCodeRuntimeTests: XCTestCase {
    func testGeneratedScriptThroughPrototypeRuntime() throws {
      guard let path = ProcessInfo.processInfo.environment["TALLYLANE_SYNTHETIC_SCRIPT"] else {
        throw XCTSkip(
          "Run through Tools/CodeModeExperiment/run.sh to supply synthetic model output.")
      }
      let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
      defer { try? file.close() }
      let bytes = try XCTUnwrap(file.read(upToCount: 4_097))
      XCTAssertLessThanOrEqual(bytes.count, 4_096)
      let script = try XCTUnwrap(String(data: bytes, encoding: .utf8))
      XCTAssertEqual(
        SyntheticCodeRuntime.run(script, grants: [.sum]),
        .accepted(total: 200, sourceIDs: ["a", "b"], components: [], calls: 1))
    }
  }
#endif
