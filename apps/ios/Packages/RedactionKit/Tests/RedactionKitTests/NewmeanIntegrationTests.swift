import XCTest

@testable import RedactionKit

/// Downloads/runs the real multilingual model.
///
/// Opt in with RUN_MODEL_TESTS=1.
final class NewmeanIntegrationTests: XCTestCase {
  func testVietnamesePersonAndEmail() async throws {
    guard ProcessInfo.processInfo.environment["RUN_MODEL_TESTS"] == "1" else {
      throw XCTSkip("Set RUN_MODEL_TESTS=1 to run the NewmeanPII model.")
    }
    let detector = NewmeanPIIDetector(size: .medium)
    let spans = try await detector.detect(
      "Xin chào, tôi là Nguyễn Văn An, email an.nguyen@example.com.")
    XCTAssertTrue(spans.contains { $0.label == .person }, "\(spans)")
    XCTAssertTrue(spans.contains { $0.label == .email }, "\(spans)")
  }
}
