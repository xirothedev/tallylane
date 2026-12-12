import RedactionKit
import XCTest

final class RedactionKitTests: XCTestCase {
  func testDeterministicLayerFindsAmountAndAccount() {
    let text = "TK 1234567890 tại VCB bị trừ 250,000 VND."
    let spans = DeterministicDetector().detect(in: text)
    XCTAssertTrue(spans.contains { $0.label == .bankAccount })
    XCTAssertTrue(spans.contains { $0.label == .amount })
  }

  func testVaultRoundTrip() {
    let text = "Chuyển 15.000.000 VND cho An."
    let spans = DeterministicDetector().detect(in: text)
    let vault = RedactionVault()
    let redacted = vault.apply(spans: spans, to: text)
    XCTAssertTrue(redacted.contains("{{p1:amount}}"), redacted)
    XCTAssertEqual(vault.restore(redacted), text)
  }
}
