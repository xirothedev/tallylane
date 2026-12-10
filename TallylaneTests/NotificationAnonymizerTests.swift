#if canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class NotificationAnonymizerTests: XCTestCase {
    func testAccountNumbersKeepTheirLastFourDigits() {
      XCTAssertEqual(NotificationAnonymizer.anonymize("TK 19031234567888"), "TK **********7888")
    }

    func testBalanceDigitsBecomeNines() {
      XCTAssertEqual(NotificationAnonymizer.anonymize("SD: 5.000.000 VND"), "SD: 9.999.999 VND")
    }

    func testEmailLocalPartIsMasked() {
      XCTAssertEqual(NotificationAnonymizer.anonymize("nguyenvanan@gmail.com"), "***@gmail.com")
    }

    func testNameInAMemoBecomesThePlaceholder() {
      XCTAssertEqual(
        NotificationAnonymizer.anonymize("TRAN THI B chuyen tien"),
        "NGUYEN VAN A chuyen tien")
    }

    func testAmountAndReferenceAreKept() {
      let text = "GD: -20,000VND. Ma tham chieu 123456"
      XCTAssertEqual(NotificationAnonymizer.anonymize(text), text)
    }

    func testPayloadFieldsAreAllAnonymized() {
      let payload = NotificationAnonymizer.anonymizePayload(
        title: "TK 19031234567888", subtitle: "TRAN THI B", body: "SD: 5.000.000 VND",
        sender: "nguyenvanan@gmail.com")
      XCTAssertEqual(payload.title, "TK **********7888")
      XCTAssertEqual(payload.subtitle, "NGUYEN VAN A")
      XCTAssertEqual(payload.body, "SD: 9.999.999 VND")
      XCTAssertEqual(payload.sender, "***@gmail.com")
    }

    func testPrefixedAccountLabelKeepsLastFourWithoutCrashing() {
      // The account label is not at index 0, so the group range is offset from the token.
      XCTAssertEqual(
        NotificationAnonymizer.anonymize("So du TK 19031234567888"),
        "So du TK **********7888")
    }

    func testLongBalanceDigitsAreAllReplaced() {
      // A 10+ digit balance must not keep its last four digits through account masking.
      XCTAssertEqual(NotificationAnonymizer.anonymize("SD: 19031234567888"), "SD: 99999999999999")
      XCTAssertEqual(
        NotificationAnonymizer.anonymize("SD: 19031234567888 VND"), "SD: 99999999999999 VND")
    }

    func testBalanceAfterAnAccountNumber() {
      XCTAssertEqual(
        NotificationAnonymizer.anonymize("So du TK 1903***888: 5.000.000"),
        "So du TK *******888: 9.999.999")
    }
  }
#endif
