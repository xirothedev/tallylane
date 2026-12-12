import XCTest

@testable import RedactionKit

private struct FixedDetector: PIIDetecting {
  let spans: [DetectedSpan]
  func detect(_ text: String) async throws -> [DetectedSpan] { spans }
}

private struct ThrowingDetector: PIIDetecting {
  struct Boom: Error {}
  func detect(_ text: String) async throws -> [DetectedSpan] { throw Boom() }
}

final class RedactionServiceTests: XCTestCase {
  func testDeterministicSpanWinsOverModelOverlap() async throws {
    let text = "Chuyển 250,000 VND cho An."
    let amountRange = try XCTUnwrap(text.range(of: "250,000 VND"))
    let modelSpan = DetectedSpan(range: amountRange, label: .financial, source: .model)
    let service = RedactionService(detector: FixedDetector(spans: [modelSpan]))
    let result = try await service.redact(text)
    XCTAssertTrue(result.text.contains("{{p1:amount}}"), result.text)
    XCTAssertEqual(result.vault.restore(result.text), text)
  }

  func testModelSpanIsKeptWhenNoOverlap() async throws {
    let text = "Xin chào Nguyễn Văn An."
    let nameRange = try XCTUnwrap(text.range(of: "Nguyễn Văn An"))
    let modelSpan = DetectedSpan(range: nameRange, label: .person, source: .model)
    let service = RedactionService(detector: FixedDetector(spans: [modelSpan]))
    let result = try await service.redact(text)
    XCTAssertTrue(result.text.contains("{{p1:person}}"), result.text)
    XCTAssertEqual(result.vault.restore(result.text), text)
  }

  func testFailsClosedWhenModelLayerFails() async {
    let service = RedactionService(detector: ThrowingDetector())
    do {
      _ = try await service.redact("Chuyển 250,000 VND")
      XCTFail("Expected the service to throw")
    } catch is ThrowingDetector.Boom {
      // Expected: no unredacted text is returned.
    } catch {
      XCTFail("Unexpected error: \(error)")
    }
  }
}
