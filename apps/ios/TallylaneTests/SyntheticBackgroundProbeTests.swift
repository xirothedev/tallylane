#if DEBUG
  import Foundation
  @testable import TallylanePrototype
  import XCTest

  @MainActor
  final class SyntheticBackgroundProbeTests: XCTestCase {
    func testDisabledByDefaultAndEnableDoesNotStartWork() async {
      let probe = SyntheticBackgroundProbe()
      let occurrence = UUID()
      let initial = await probe.start(occurrence: occurrence)
      XCTAssertEqual(initial, .disabled)
      await probe.enable()
      let count = await probe.completedCount()
      XCTAssertEqual(count, 0)
      let started = await probe.start(occurrence: occurrence)
      guard case .started = started else { return XCTFail("Expected explicit start") }
    }

    func testRunningAndCompletedOccurrenceAreNotStartedTwice() async {
      let probe = SyntheticBackgroundProbe()
      let occurrence = UUID()
      await probe.enable()
      let first = await probe.start(occurrence: occurrence)
      guard case .started(let attempt) = first else { return XCTFail("Expected start") }
      let concurrent = await probe.start(occurrence: occurrence)
      XCTAssertEqual(concurrent, .alreadyRunning)
      let completed = await probe.complete(attempt)
      let repeatedCompletion = await probe.complete(attempt)
      let retry = await probe.start(occurrence: occurrence)
      let count = await probe.completedCount()
      XCTAssertTrue(completed)
      XCTAssertFalse(repeatedCompletion)
      XCTAssertEqual(retry, .alreadyCompleted)
      XCTAssertEqual(count, 1)
    }

    func testExpiredAttemptCannotCompleteOrExpireItsRetry() async {
      let probe = SyntheticBackgroundProbe()
      let occurrence = UUID()
      await probe.enable()
      let first = await probe.start(occurrence: occurrence)
      guard case .started(let old) = first else { return XCTFail("Expected first attempt") }
      await probe.expire(old)
      let retry = await probe.start(occurrence: occurrence)
      guard case .started(let current) = retry else { return XCTFail("Expected retry") }
      await probe.expire(old)
      let staleCompletion = await probe.complete(old)
      let accepted = await probe.complete(current)
      XCTAssertFalse(staleCompletion)
      XCTAssertTrue(accepted)
    }

    func testDisableInvalidatesActiveAttemptButRetainsCompletedOccurrence() async {
      let probe = SyntheticBackgroundProbe()
      let done = UUID()
      let pending = UUID()
      await probe.enable()
      let first = await probe.start(occurrence: done)
      guard case .started(let doneAttempt) = first else { return XCTFail("Expected start") }
      let completed = await probe.complete(doneAttempt)
      XCTAssertTrue(completed)
      let second = await probe.start(occurrence: pending)
      guard case .started(let pendingAttempt) = second else { return XCTFail("Expected start") }
      await probe.disable()
      let stale = await probe.complete(pendingAttempt)
      XCTAssertFalse(stale)
      await probe.enable()
      let doneAgain = await probe.start(occurrence: done)
      let retried = await probe.start(occurrence: pending)
      XCTAssertEqual(doneAgain, .alreadyCompleted)
      guard case .started = retried else { return XCTFail("Expected pending retry") }
    }

    func testDistinctOccurrencesCompleteIndependently() async {
      let probe = SyntheticBackgroundProbe()
      await probe.enable()
      let first = await probe.start(occurrence: UUID())
      let second = await probe.start(occurrence: UUID())
      guard case .started(let left) = first, case .started(let right) = second else {
        return XCTFail("Expected distinct starts")
      }
      let completedA = await probe.complete(left)
      let completedB = await probe.complete(right)
      let count = await probe.completedCount()
      XCTAssertTrue(completedA)
      XCTAssertTrue(completedB)
      XCTAssertEqual(count, 2)
    }

    func testConcurrentStartsAcceptOnlyOneAttempt() async {
      let probe = SyntheticBackgroundProbe()
      let occurrence = UUID()
      await probe.enable()
      let outcomes = await withTaskGroup(of: SyntheticBackgroundProbe.Start.self) { group in
        for _ in 0..<10 {
          group.addTask { await probe.start(occurrence: occurrence) }
        }
        var values: [SyntheticBackgroundProbe.Start] = []
        for await value in group { values.append(value) }
        return values
      }
      let starts = outcomes.filter {
        if case .started = $0 { return true }
        return false
      }
      let running = outcomes.filter { $0 == .alreadyRunning }
      XCTAssertEqual(starts.count, 1)
      XCTAssertEqual(running.count, 9)
    }
  }
#endif
