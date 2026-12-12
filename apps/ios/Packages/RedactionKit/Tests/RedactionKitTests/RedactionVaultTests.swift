import XCTest

@testable import RedactionKit

final class RedactionVaultTests: XCTestCase {
  func testTokenIsStablePerValueAndTyped() {
    let vault = RedactionVault()
    let first = vault.token(for: "0912 345 678", label: .phone)
    let second = vault.token(for: "0912 345 678", label: .phone)
    XCTAssertEqual(first, second)
    XCTAssertEqual(first, "{{p1:phone}}")
    XCTAssertEqual(vault.token(for: "a@b.com", label: .email), "{{p2:email}}")
  }

  func testRestoreRoundTrip() {
    let vault = RedactionVault()
    let phone = vault.token(for: "0912 345 678", label: .phone)
    let email = vault.token(for: "a@b.com", label: .email)
    let redacted = "Gọi \(phone), mail \(email)."
    XCTAssertEqual(vault.restore(redacted), "Gọi 0912 345 678, mail a@b.com.")
  }

  func testUnknownTokenIsNotGuessed() {
    XCTAssertEqual(RedactionVault().restore("{{p9:person}}"), "{{p9:person}}")
  }

  func testApplyUsesOriginalSlices() {
    let text = "Chuyển 15.000.000 VND cho An."
    let detector = DeterministicDetector()
    let spans = detector.detect(in: text)
    let vault = RedactionVault()
    let redacted = vault.apply(spans: spans, to: text)
    XCTAssertTrue(redacted.contains("{{p1:amount}}"))
    XCTAssertEqual(vault.restore(redacted), text)
  }
}
