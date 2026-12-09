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

    func testBalanceAfterAnAccountNumber() {
      XCTAssertEqual(
        NotificationAnonymizer.anonymize("So du TK 1903***888: 5.000.000"),
        "So du TK *******888: 9.999.999")
    }
  }
#endif
