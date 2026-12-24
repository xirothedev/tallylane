#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class NotificationSightingTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_765_240_000)

    private func sighting(
      amount: Int64, direction: Spending.Direction, balance: Int64? = nil,
      secondsLater: TimeInterval, source: NotificationInput.Source = .mbBank
    ) throws -> NotificationInput.Sighting {
      try NotificationFixtures.sighting(
        amount: amount, direction: direction, balance: balance,
        at: base.addingTimeInterval(secondsLater), source: source)
    }

    func testSameAmountWithinThreeMinutesIsOnlyPossibleWithoutBalanceEvidence() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 0),
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 120)),
        .possible)
    }

    func testEqualBalancesConfirmTheSamePaymentWithinThreeMinutes() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, balance: 15_517, secondsLater: 0),
          try sighting(amount: 20_000, direction: .outflow, balance: 15_517, secondsLater: 120)),
        .same)
    }

    func testOneSidedBalanceStaysPossible() throws {
      XCTAssertEqual(
        NotificationInput.assessSighting(
          try sighting(amount: 20_000, direction: .outflow, balance: 15_517, secondsLater: 0),
          try sighting(amount: 20_000, direction: .outflow, secondsLater: 120)),
        .possible)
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
        .possible)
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

    func testExtremeAmountsDoNotOverflowTheFeeComparison() throws {
      XCTAssertFalse(
        NotificationInput.amountsAgree(
          try Money(minorUnits: .min, currencyCode: "VND"),
          try Money(minorUnits: .max, currencyCode: "VND")))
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
