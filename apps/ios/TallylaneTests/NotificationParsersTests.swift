#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  /// Payloads come from the upstream reference fixtures of my-money-went-bot (MIT,
  /// tests/fixtures/noti).
  ///
  /// They are format references from another project, not our own device evidence.
  @MainActor
  final class NotificationParsersTests: XCTestCase {
    func testTechcombankInflow() throws {
      let draft = try NotificationInput.parse(
        title: "+ VND 10,000",
        body: "Account: ******1111\nBalance: VND 9,999,999\nNGUYEN VAN A chuyen tien",
        source: .tcb)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 10_000)
      XCTAssertEqual(draft.reading.movement.direction, .inflow)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 9_999_999)
      XCTAssertEqual(draft.reading.accountHint, "******1111")
      XCTAssertEqual(draft.detail, "NGUYEN VAN A chuyen tien")
      XCTAssertNil(draft.reading.occurredAt)
    }

    func testTechcombankOutflow() throws {
      let draft = try NotificationInput.parse(
        title: "- VND 10,000",
        body: "Account: ******2222\nBalance: VND 99,999\nNGUYEN VAN A. Ma tham chieu 123456",
        source: .tcb)
      XCTAssertEqual(draft.reading.movement.direction, .outflow)
    }

    func testTechcombankMemoNeverOverridesTheBalanceLine() throws {
      let draft = try NotificationInput.parse(
        title: "- VND 10,000",
        body: "Account: ******1111\nBalance: VND 9,999,999\nBalance: VND 1",
        source: .tcb)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 9_999_999)
    }

    func testOCBInflowWithoutAYear() throws {
      let draft = try NotificationInput.parse(
        body:
          "08/12 15:14\nTài khoản: 123456\nSố tiền: +2,000 VND\nSố dư: 1,234,567 VND\nNội "
          + "dung: NGUYEN VAN A chuyen tien",
        source: .ocb)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 2_000)
      XCTAssertEqual(draft.reading.movement.direction, .inflow)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 1_234_567)
      XCTAssertEqual(draft.reading.accountHint, "123456")
      XCTAssertEqual(draft.detail, "NGUYEN VAN A chuyen tien")
      XCTAssertEqual(draft.reading.occurredAt?.month, 12)
      XCTAssertEqual(draft.reading.occurredAt?.day, 8)
      XCTAssertEqual(draft.reading.occurredAt?.hour, 15)
      XCTAssertNil(draft.reading.occurredAt?.year)
    }

    func testOCBWithoutItsLabelsIsUnrecognized() {
      XCTAssertThrowsError(
        try NotificationInput.parse(body: "Tài khoản: 123456", source: .ocb)
      ) { error in
        XCTAssertEqual(error as? NotificationInput.ParseError, .unrecognized)
      }
    }

    func testTPBankRequiresTheWholeDocumentedShape() {
      let withoutAvailableBalance =
        "(TPBank): 08/12/26;15:15\nTK: xxxx1234567\nPS:+2.000VND\nSD: 1.234.567VND\nND: x\nSO "
        + "GD: 999ITC0000000001"
      XCTAssertThrowsError(
        try NotificationInput.parse(body: withoutAvailableBalance, source: .tpb))
      let referenceNotLast =
        "(TPBank): 08/12/26;15:15\nTK: xxxx1234567\nPS:+2.000VND\nSD: 1.234.567VND\nSD KHA "
        + "DUNG: 1.234.567VND\nSO GD: 999ITC0000000001\nND: x"
      XCTAssertThrowsError(try NotificationInput.parse(body: referenceNotLast, source: .tpb))
    }

    func testGenericSourceFindsASignedAmountOnly() throws {
      let draft = try NotificationInput.parse("Bạn đã thanh toán -50,000VND", source: .other)
      XCTAssertEqual(draft.source, .other)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 50_000)
      XCTAssertEqual(draft.reading.movement.direction, .outflow)
      XCTAssertNil(draft.reading.movement.balance)
    }

    func testTPBankUsesDotGroupingAndLastLineReference() throws {
      let draft = try NotificationInput.parse(
        body:
          "(TPBank): 08/12/26;15:15\nTK: xxxx1234567\nPS:+2.000VND\nSD: 1.234.567VND\nSD KHA "
          + "DUNG: 1.234.567VND\nND: NGUYEN VAN A chuyen tien\nSO GD: 999ITC0000000001",
        source: .tpb)
      XCTAssertEqual(draft.reading.movement.amount.minorUnits, 2_000)
      XCTAssertEqual(draft.reading.movement.direction, .inflow)
      XCTAssertEqual(draft.reading.movement.balance?.minorUnits, 1_234_567)
      XCTAssertEqual(draft.reading.accountHint, "xxxx1234567")
      XCTAssertEqual(draft.reference, "999ITC0000000001")
      XCTAssertEqual(draft.reading.occurredAt?.year, 2026)
      XCTAssertEqual(draft.reading.occurredAt?.minute, 15)
    }
  }
#endif
