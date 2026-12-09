#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylanePrototype

  @MainActor
  final class SyntheticMemoryEpochProbeTests: XCTestCase {
    func testInactiveAndInvalidSourcesCannotStart() async {
      let probe = SyntheticMemoryEpochProbe()
      let account = UUID()
      let source = SyntheticMemoryEpochProbe.Source(id: UUID(), version: 1)
      let inactive = await probe.start(sources: [source])
      XCTAssertEqual(inactive, .inactive)
      let active = await probe.activate(account: account, sources: [source])
      XCTAssertTrue(active)
      let empty = await probe.start(sources: [])
      let duplicate = await probe.start(sources: [source, source])
      let stale = await probe.start(sources: [.init(id: source.id, version: 2)])
      XCTAssertEqual(empty, .invalidSources)
      XCTAssertEqual(duplicate, .invalidSources)
      XCTAssertEqual(stale, .invalidSources)
      let invalid = await probe.activate(account: UUID(), sources: [.init(id: UUID(), version: 0)])
      XCTAssertFalse(invalid)
      let afterFailure = await probe.start(sources: [source])
      XCTAssertEqual(afterFailure, .inactive)
    }

    func testSourceEditAndRollbackCannotReviveOldAttempt() async {
      let probe = SyntheticMemoryEpochProbe()
      let source = SyntheticMemoryEpochProbe.Source(id: UUID(), version: 1)
      _ = await probe.activate(account: UUID(), sources: [source])
      let first = await probe.start(sources: [source])
      guard case .started(let attempt) = first else { return XCTFail("Expected attempt") }
      await probe.changeSource(source.id, version: 2)
      await probe.changeSource(source.id, version: 1)
      let stale = await probe.complete(attempt)
      XCTAssertFalse(stale)
      let retry = await probe.start(sources: [source])
      guard case .started(let current) = retry else { return XCTFail("Expected retry") }
      let accepted = await probe.complete(current)
      XCTAssertTrue(accepted)
    }

    func testAccountSwitchInvalidationAndDisableRejectOldAttempts() async {
      let probe = SyntheticMemoryEpochProbe()
      let account = UUID()
      let source = SyntheticMemoryEpochProbe.Source(id: UUID(), version: 1)
      _ = await probe.activate(account: account, sources: [source])
      let started = await probe.start(sources: [source])
      guard case .started(let attempt) = started else { return XCTFail("Expected attempt") }
      _ = await probe.activate(account: UUID(), sources: [source])
      _ = await probe.activate(account: account, sources: [source])
      let oldAccount = await probe.complete(attempt)
      XCTAssertFalse(oldAccount)
      let next = await probe.start(sources: [source])
      guard case .started(let pending) = next else { return XCTFail("Expected attempt") }
      await probe.invalidate()
      let invalidated = await probe.complete(pending)
      XCTAssertFalse(invalidated)
      let last = await probe.start(sources: [source])
      guard case .started(let disabled) = last else { return XCTFail("Expected attempt") }
      await probe.disable()
      let afterDisable = await probe.complete(disabled)
      XCTAssertFalse(afterDisable)
    }

    func testDeletedSourceAndConcurrentCompletionsFailClosed() async {
      let probe = SyntheticMemoryEpochProbe()
      let source = SyntheticMemoryEpochProbe.Source(id: UUID(), version: 1)
      _ = await probe.activate(account: UUID(), sources: [source])
      let started = await probe.start(sources: [source])
      guard case .started(let attempt) = started else { return XCTFail("Expected attempt") }
      let outcomes = await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<10 { group.addTask { await probe.complete(attempt) } }
        var results: [Bool] = []
        for await result in group { results.append(result) }
        return results
      }
      XCTAssertEqual(outcomes.filter { $0 }.count, 1)
      let count = await probe.completedCount()
      XCTAssertEqual(count, 1)
      let pending = await probe.start(sources: [source])
      guard case .started(let next) = pending else { return XCTFail("Expected attempt") }
      await probe.changeSource(source.id, version: nil)
      let completed = await probe.complete(next)
      let missing = await probe.start(sources: [source])
      XCTAssertFalse(completed)
      XCTAssertEqual(missing, .invalidSources)
    }
  }
#endif
