#if canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

  @MainActor
  final class NotificationSightingTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_765_240_000)

    private func sighting(
      amount: Int64, direction: Spending.Direction, secondsLater: TimeInterval,
      source: NotificationInput.Source = .mb
    ) throws -> NotificationInput.Sighting {
      NotificationInput.Sighting(
        source: source,
        amount: try Money(minorUnits: amount, currencyCode: "VND"),
        direction: direction,
        occurredAt: base.addingTimeInterval(secondsLater),
        balance: nil,
        payee: nil)
    }

    func testSameAmountWithinThreeMinutesIsTheSamePayment() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 120)),
        .samePayment)
    }

    func testLateNoticeIsPossibleNotCertain() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 600)),
        .possible)
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 1_200)),
        .distinct)
    }

    func testASmallFeeDoesNotSplitOnePayment() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 32_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 32_300, direction: .outflow, secondsLater: 30)),
        .samePayment)
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 45_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 46_000, direction: .outflow, secondsLater: 30)),
        .distinct)
    }

    func testOppositeLegsWithinAMinuteAreAnOwnTransfer() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 50_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 50_000, direction: .inflow, secondsLater: 30, source: .tcb)),
        .ownTransfer)
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 50_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 50_000, direction: .inflow, secondsLater: 120, source: .tcb)),
        .distinct)
    }

    func testBothLegsFromOneAppAreNotOwnTransferEvidence() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 50_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 50_000, direction: .inflow, secondsLater: 30)),
        .distinct)
    }

    func testDifferentAmountsOrCurrenciesNeverAgree() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 21_000, direction: .outflow, secondsLater: 30)),
        .distinct)
      XCTAssertFalse(
        NotificationInput.amountsAgree(
          try Money(minorUnits: 20_000, currencyCode: "VND"),
          try Money(minorUnits: 20_000, currencyCode: "USD")))
    }
  }
#endif
