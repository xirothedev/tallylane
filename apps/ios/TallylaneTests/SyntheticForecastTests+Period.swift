#if DEBUG && canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticForecastTests {
    func testForecastMonthUsesExplicitTimeZoneAndHalfOpenBoundaries() async throws {
      let asOf = Date(timeIntervalSince1970: 1_738_368_000)
      let vietnam = try SyntheticForecastPeriod.current(asOf: asOf)
      XCTAssertEqual(vietnam.timeZoneIdentifier, "Asia/Ho_Chi_Minh")
      XCTAssertEqual(vietnam.start, Date(timeIntervalSince1970: 1_738_342_800))
      XCTAssertEqual(vietnam.end, Date(timeIntervalSince1970: 1_740_762_000))
      XCTAssertTrue(vietnam.contains(vietnam.start))
      XCTAssertTrue(vietnam.contains(vietnam.end.addingTimeInterval(-0.001)))
      XCTAssertFalse(vietnam.contains(vietnam.start.addingTimeInterval(-0.001)))
      XCTAssertFalse(vietnam.contains(vietnam.end))

      let losAngeles = try SyntheticForecastPeriod.current(
        asOf: asOf, timeZoneIdentifier: "America/Los_Angeles")
      XCTAssertNotEqual(vietnam.start, losAngeles.start)
      XCTAssertEqual(vietnam, try SyntheticForecastPeriod.current(asOf: asOf))
    }

    func testForecastMonthHandlesLeapYearAndDaylightSavingTransition() async throws {
      let february = try SyntheticForecastPeriod.current(
        asOf: Date(timeIntervalSince1970: 1_708_000_000),
        timeZoneIdentifier: "America/New_York")
      XCTAssertEqual(february.start, Date(timeIntervalSince1970: 1_706_763_600))
      XCTAssertEqual(february.end, Date(timeIntervalSince1970: 1_709_269_200))

      let march = try SyntheticForecastPeriod.current(
        asOf: Date(timeIntervalSince1970: 1_710_000_000),
        timeZoneIdentifier: "America/Los_Angeles")
      XCTAssertEqual(march.start, Date(timeIntervalSince1970: 1_709_280_000))
      XCTAssertEqual(march.end, Date(timeIntervalSince1970: 1_711_954_800))
    }

    func testOneInstantFallsInDifferentMonthsAcrossTimeZones() async throws {
      let asOf = Date(timeIntervalSince1970: 1_740_789_000)
      let utc = try SyntheticForecastPeriod.current(asOf: asOf, timeZoneIdentifier: "UTC")
      let losAngeles = try SyntheticForecastPeriod.current(
        asOf: asOf, timeZoneIdentifier: "America/Los_Angeles")
      let kiritimati = try SyntheticForecastPeriod.current(
        asOf: asOf, timeZoneIdentifier: "Pacific/Kiritimati")
      var utcCalendar = Calendar(identifier: .gregorian)
      utcCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
      var losAngelesCalendar = Calendar(identifier: .gregorian)
      losAngelesCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
      var kiritimatiCalendar = Calendar(identifier: .gregorian)
      kiritimatiCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
      XCTAssertEqual(utcCalendar.component(.month, from: asOf), 3)
      XCTAssertEqual(losAngelesCalendar.component(.month, from: asOf), 2)
      XCTAssertEqual(kiritimatiCalendar.component(.month, from: asOf), 3)
      XCTAssertNotEqual(utc.start, losAngeles.start)
      XCTAssertNotEqual(utc.end, losAngeles.end)
      XCTAssertTrue(utc.contains(asOf))
      XCTAssertTrue(losAngeles.contains(asOf))
      XCTAssertTrue(kiritimati.contains(asOf))
    }

    func testForecastMonthRejectsInvalidDateAndTimeZone() async throws {
      XCTAssertThrowsError(
        try SyntheticForecastPeriod.current(asOf: Date(timeIntervalSince1970: .nan))
      ) {
        XCTAssertEqual($0 as? SyntheticForecastPeriod.Error, .invalidDate)
      }
      XCTAssertThrowsError(
        try SyntheticForecastPeriod.current(
          asOf: Date(timeIntervalSince1970: 0), timeZoneIdentifier: "Invalid/Nowhere")
      ) {
        XCTAssertEqual($0 as? SyntheticForecastPeriod.Error, .invalidTimeZone)
      }
    }

  }
#endif
