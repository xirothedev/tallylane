#if canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  /// Payloads come from the upstream reference fixtures of my-money-went-bot (MIT,
  /// tests/fixtures/noti). They are format references from another project, not our
  /// own device evidence.
  @MainActor
  final class NotificationParsersTests: XCTestCase {
    func testTechcombankInflow() throws {
      let draft = try NotificationInput.parse(
        title: "+ VND 10,000",
        body: "Account: ******1111\nBalance: VND 9,999,999\nNGUYEN VAN A chuyen tien",
        source: .tcb)
      XCTAssertEqual(draft.amount.minorUnits, 10_000)
      XCTAssertEqual(draft.direction, .inflow)
      XCTAssertEqual(draft.balance?.minorUnits, 9_999_999)
      XCTAssertEqual(draft.accountHint, "******1111")
      XCTAssertEqual(draft.detail, "NGUYEN VAN A chuyen tien")
      XCTAssertNil(draft.occurredAt)
    }

    func testTechcombankOutflow() throws {
      let draft = try NotificationInput.parse(
        title: "- VND 10,000",
        body: "Account: ******2222\nBalance: VND 99,999\nNGUYEN VAN A. Ma tham chieu 123456",
        source: .tcb)
      XCTAssertEqual(draft.direction, .outflow)
    }

    func testTechcombankMemoNeverOverridesTheBalanceLine() throws {
      let draft = try NotificationInput.parse(
        title: "- VND 10,000",
        body: "Account: ******1111\nBalance: VND 9,999,999\nBalance: VND 1",
        source: .tcb)
      XCTAssertEqual(draft.balance?.minorUnits, 9_999_999)
    }

    func testOCBInflowWithoutAYear() throws {
      let draft = try NotificationInput.parse(
        body: "08/12 15:14\nTài khoản: 123456\nSố tiền: +2,000 VND\nSố dư: 1,234,567 VND\nNội dung: NGUYEN VAN A chuyen tien",
        source: .ocb)
      XCTAssertEqual(draft.amount.minorUnits, 2_000)
      XCTAssertEqual(draft.direction, .inflow)
      XCTAssertEqual(draft.balance?.minorUnits, 1_234_567)
      XCTAssertEqual(draft.accountHint, "123456")
      XCTAssertEqual(draft.detail, "NGUYEN VAN A chuyen tien")
      XCTAssertEqual(draft.occurredAt?.month, 12)
      XCTAssertEqual(draft.occurredAt?.day, 8)
      XCTAssertEqual(draft.occurredAt?.hour, 15)
      XCTAssertNil(draft.occurredAt?.year)
    }

    func testOCBWithoutItsLabelsIsUnrecognized() {
      XCTAssertThrowsError(
        try NotificationInput.parse(body: "Tài khoản: 123456", source: .ocb)
      ) { error in
        XCTAssertEqual(error as? NotificationInput.ParseError, .unrecognized)
      }
    }

    func testTPBankUsesDotGroupingAndLastLineReference() throws {
      let draft = try NotificationInput.parse(
        body: "(TPBank): 08/12/26;15:15\nTK: xxxx1234567\nPS:+2.000VND\nSD: 1.234.567VND\nSD KHA DUNG: 1.234.567VND\nND: NGUYEN VAN A chuyen tien\nSO GD: 999ITC0000000001",
        source: .tpb)
      XCTAssertEqual(draft.amount.minorUnits, 2_000)
      XCTAssertEqual(draft.direction, .inflow)
      XCTAssertEqual(draft.balance?.minorUnits, 1_234_567)
      XCTAssertEqual(draft.accountHint, "xxxx1234567")
      XCTAssertEqual(draft.reference, "999ITC0000000001")
      XCTAssertEqual(draft.occurredAt?.year, 2026)
      XCTAssertEqual(draft.occurredAt?.minute, 15)
    }
  }
#endif
