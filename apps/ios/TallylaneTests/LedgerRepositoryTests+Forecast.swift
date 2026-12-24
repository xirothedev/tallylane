#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  extension LedgerRepositoryTests {
    #if DEBUG
      func testSyntheticForecastLedgerSnapshotTracksVersionsAndDeletion() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let id = UUID()
        let deletedID = UUID()
        try store.create(id: id, value: sample(amount: 100))
        try store.create(id: deletedID, value: sample(amount: 40))
        let old = SyntheticForecast.Source(id: id, version: 1)
        let deleted = SyntheticForecast.Source(id: deletedID, version: 1)
        let missing = SyntheticForecast.Source(id: UUID(), version: 1)
        let invalid = SyntheticForecast.Source(id: id, version: 0)

        let before = try store.syntheticForecastLedgerSnapshot(
          sources: [old, deleted, missing, invalid])
        XCTAssertEqual(before.states[old], .current)
        XCTAssertEqual(before.currentValues[old]?.minorUnits, 100)
        XCTAssertEqual(before.states[deleted], .current)
        XCTAssertEqual(before.states[missing], .missing)
        XCTAssertEqual(before.states[invalid], .missing)

        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 200), origin: "manual",
          at: Date(timeIntervalSince1970: 10))
        try store.delete(id: deletedID, expectedVersion: 1, removeHistory: true)
        let current = SyntheticForecast.Source(id: id, version: 2)
        let future = SyntheticForecast.Source(id: id, version: 3)
        let after = try store.syntheticForecastLedgerSnapshot(
          sources: [old, current, future, deleted, missing])
        XCTAssertEqual(before.states[old], .current)
        XCTAssertEqual(before.currentValues[old]?.minorUnits, 100)
        XCTAssertEqual(after.states[old], .stale)
        XCTAssertNil(after.currentValues[old])
        XCTAssertEqual(after.states[current], .current)
        XCTAssertEqual(after.currentValues[current]?.minorUnits, 200)
        XCTAssertEqual(after.states[future], .missing)
        XCTAssertEqual(after.states[deleted], .deleted)
        XCTAssertNil(after.currentValues[deleted])
        XCTAssertEqual(after.states[missing], .missing)

        let oldValue = try XCTUnwrap(before.currentValues[old])
        let oldActual = SyntheticForecast.Actual(
          id: id,
          entry: .init(
            amount: try Money(minorUnits: oldValue.minorUnits, currencyCode: oldValue.currencyCode),
            direction: .outflow, meaning: .expense, amountConfirmed: true,
            directionConfirmed: true, meaningConfirmed: true),
          settledOccurrence: nil, sources: [old])
        let forecast = try SyntheticForecast.calculate(
          actual: [oldActual], remaining: [], coverageComplete: true, sourceStates: after.states)
        XCTAssertNil(forecast["VND"]?.totalMinorUnits)
        XCTAssertEqual(forecast["VND"]?.actualMinorUnits, 0)
        XCTAssertEqual(forecast["VND"]?.sourceIssues, [.init(source: old, state: .stale)])
      }

      func testSyntheticForecastInputsApplyPeriodAndFlagUnavailableOrFutureSources() async throws {
        let (url, directory) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LedgerRepository(url: url)
        let asOf = Date(timeIntervalSince1970: 1_739_595_600)
        let period = try SyntheticForecastPeriod.current(asOf: asOf)
        let start = UUID()
        let previous = UUID()
        let end = UUID()
        let future = UUID()
        let zero = UUID()
        try store.create(id: start, value: sample(amount: 100, occurredAt: period.start))
        try store.create(
          id: previous, value: sample(amount: 300, occurredAt: period.start.addingTimeInterval(-1)))
        try store.create(id: end, value: sample(amount: 200, occurredAt: period.end))
        try store.create(
          id: future, value: sample(amount: 400, occurredAt: asOf.addingTimeInterval(1)))
        try store.create(id: zero, value: sample(amount: 0, occurredAt: asOf))
        let missing = SyntheticForecast.Source(id: UUID(), version: 1)
        let startSource = SyntheticForecast.Source(id: start, version: 1)
        let futureSource = SyntheticForecast.Source(id: future, version: 1)
        let sources =
          [startSource, startSource]
          + [previous, end, future, zero].map { SyntheticForecast.Source(id: $0, version: 1) }
          + [missing]

        let inputs = try store.syntheticForecastLedgerInputs(sources: sources, period: period)
        XCTAssertEqual(inputs.actual.map(\.id), [start, zero])
        XCTAssertEqual(inputs.unavailableSources, [missing])
        XCTAssertEqual(inputs.futureDatedSources, [futureSource])
        XCTAssertTrue(inputs.needsReview)
        let forecast = try inputs.calculateActuals()
        XCTAssertEqual(forecast["VND"]?.actualMinorUnits, 100)
        XCTAssertEqual(forecast["VND"]?.transactionsNeedingReview, [zero])
        XCTAssertNil(forecast["VND"]?.totalMinorUnits)

        let currentOnly = try store.syntheticForecastLedgerInputs(
          sources: [startSource], period: period)
        XCTAssertFalse(currentOnly.needsReview)
        let actualOnly = try currentOnly.calculateActuals()
        XCTAssertEqual(actualOnly["VND"]?.actualMinorUnits, 100)
        XCTAssertNil(actualOnly["VND"]?.totalMinorUnits)

        let utc = try SyntheticForecastPeriod.current(asOf: asOf, timeZoneIdentifier: "UTC")
        let utcInputs = try store.syntheticForecastLedgerInputs(sources: [startSource], period: utc)
        XCTAssertTrue(utcInputs.actual.isEmpty)
        XCTAssertFalse(utcInputs.needsReview)
      }

    #endif
  }
#endif
