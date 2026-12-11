#if canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class NotificationPayloadTests: XCTestCase {
    func testCleanTextKeepsNewlineAndNeutralizesControls() {
      XCTAssertEqual(NotificationPayload.cleanText("a\u{0}b"), "ab")
      XCTAssertEqual(NotificationPayload.cleanText("a\tb"), "a b")
      XCTAssertEqual(NotificationPayload.cleanText("a\r\nb"), "a\nb")
      XCTAssertEqual(NotificationPayload.cleanText("a\r\u{85}b"), "a\n\nb")
      XCTAssertEqual(NotificationPayload.cleanText("a\u{1b}b"), "ab")
    }

    func testLabelsAreBankNamesOrPackageIds() {
      XCTAssertTrue(NotificationPayload.looksLikeLabel("com.mservice.com.vn.MoMoTransfer"))
      XCTAssertTrue(NotificationPayload.looksLikeLabel("MB_Bank"))
      XCTAssertFalse(NotificationPayload.looksLikeLabel("MB Bank"))
      XCTAssertFalse(NotificationPayload.looksLikeLabel("abc1234"))
      XCTAssertFalse(NotificationPayload.looksLikeLabel("1abc"))
      XCTAssertFalse(NotificationPayload.looksLikeLabel(""))
    }

    func testFieldLengthIsBounded() {
      XCTAssertNoThrow(
        try NotificationPayload.validateField("body", String(repeating: "a", count: 200)))
      XCTAssertThrowsError(
        try NotificationPayload.validateField("body", String(repeating: "a", count: 201))
      ) { error in
        XCTAssertEqual(error as? NotificationPayload.ValidationError, .fieldTooLong("body"))
      }
    }
  }
#endif
