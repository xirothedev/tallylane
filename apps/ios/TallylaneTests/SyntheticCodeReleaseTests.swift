#if !DEBUG
  import CodeModeBridge
  import XCTest

  final class SyntheticCodeReleaseTests: XCTestCase {
    func testReleaseBridgeRejectsExecutionWithoutChangingOutput() {
      let source = "1 + 1"
      var output = [CChar](repeating: 77, count: 16)
      let status = source.withCString { pointer in
        tl_code_run(pointer, source.utf8.count, { _, _, _, _, _, _, _ in 0 }, nil, &output, 16)
      }
      XCTAssertEqual(status, 3)
      XCTAssertEqual(output, [CChar](repeating: 77, count: 16))
    }
  }
#endif
