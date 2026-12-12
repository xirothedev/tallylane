import XCTest

@testable import RedactionKit

final class DeterministicDetectorTests: XCTestCase {
  private let detector = DeterministicDetector()

  private func values(_ text: String) -> [(RedactionLabel, String)] {
    detector.detect(in: text).map { ($0.label, String(text[$0.range])) }
  }

  func testBankSMSAmountAndAccount() {
    let text = "TK 1234567890 tai VCB bi tru 250,000 VND luc 08/12/2026."
    let found = values(text)
    XCTAssertTrue(found.contains { $0.0 == .bankAccount && $0.1 == "1234567890" }, "\(found)")
    XCTAssertTrue(found.contains { $0.0 == .amount && $0.1.contains("250,000") }, "\(found)")
  }

  func testAmountWithDongSuffix() {
    XCTAssertTrue(values("Chuyển 15.000.000 VND cho An").contains { $0.0 == .amount })
    XCTAssertTrue(values("Giá 80.000đ").contains { $0.0 == .amount })
    XCTAssertTrue(values("Còn 500k").contains { $0.0 == .amount })
  }

  func testDateIsNotAmount() {
    XCTAssertFalse(values("Ngày 08/12/2026").contains { $0.0 == .amount })
  }

  func testCardRequiresLuhn() {
    let valid = values("Thẻ 4111 1111 1111 1111")
    XCTAssertTrue(valid.contains { $0.0 == .card }, "\(valid)")
    let invalid = values("Thẻ 4111 1111 1111 1112")
    XCTAssertFalse(invalid.contains { $0.0 == .card }, "\(invalid)")
  }

  func testVietnamesePhoneAndEmail() {
    let found = values("Gọi 0912 345 678 hoặc mail an.nguyen@example.com")
    XCTAssertTrue(found.contains { $0.0 == .phone })
    XCTAssertTrue(found.contains { $0.0 == .email })
  }

  func testLuhnKnownValues() {
    XCTAssertTrue(DeterministicDetector.luhn("4111111111111111"))
    XCTAssertFalse(DeterministicDetector.luhn("4111111111111112"))
    XCTAssertFalse(DeterministicDetector.luhn(""))
  }
}
