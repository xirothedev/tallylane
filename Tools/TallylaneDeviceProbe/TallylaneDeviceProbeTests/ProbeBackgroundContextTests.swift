#if os(iOS) && DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  private nonisolated final class ContextReports: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [ProbeCompletionGate.Outcome] = []
    func append(_ value: ProbeCompletionGate.Outcome) {
      lock.lock()
      defer { lock.unlock() }
      values.append(value)
    }
    func recorded() -> [ProbeCompletionGate.Outcome] {
      lock.lock()
      defer { lock.unlock() }
      return values
    }
  }

  private actor PausedContextCompletion {
    private var started = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func pause() async {
      started = true
      startWaiter?.resume()
      startWaiter = nil
      await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilStarted() async {
      if started { return }
      await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
      releaseWaiter?.resume()
      releaseWaiter = nil
    }
  }

  @MainActor
  final class ProbeBackgroundContextTests: XCTestCase {
    func testExpiredSessionCanStillCommitAndSnapshotShowsLaterResult() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let protected = ProbeProtectedStore(testing: store, validate: {})
      let occurrence = UUID()
      let attempt = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let context = ProbeBackgroundContext(
        attempt: attempt, invokedAt: 99, load: { protected }, timestamp: { 100 })
      let reports = ContextReports()
      let session = ProbeTaskSession(report: { reports.append($0) })
      let paused = PausedContextCompletion()
      XCTAssertTrue(
        session.start(
          staged: { try await context.staged() },
          recordInvocation: { try await context.recordInvocation($0) },
          complete: { id in
            await paused.pause()
            try await context.complete(id)
          }))
      await paused.waitUntilStarted()
      session.expire()
      XCTAssertEqual(reports.recorded(), [.expired])
      let before = try ProbeSnapshot.read(from: protected)
      XCTAssertTrue(before.hasStagedIntent)
      XCTAssertEqual(before.observations.first?.id, attempt)
      XCTAssertNil(before.observations.first?.completedAt)
      await paused.release()
      await session.waitForWorker()
      let after = try ProbeSnapshot.read(from: protected)
      XCTAssertFalse(after.hasStagedIntent)
      XCTAssertEqual(after.observations.first?.completedAt, 100)
      XCTAssertEqual(reports.recorded(), [.expired])
    }

    func testFakeContextRecordsInvocationAndCompletesSyntheticIntent() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let protected = ProbeProtectedStore(testing: store, validate: {})
      let occurrence = UUID()
      let attempt = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let context = ProbeBackgroundContext(
        attempt: attempt, invokedAt: 99, load: { protected }, timestamp: { 100 })
      let gate = ProbeCompletionGate()
      let result = await ProbeRunExecutor.run(
        gate: gate, staged: { try await context.staged() },
        recordInvocation: { try await context.recordInvocation($0) },
        complete: { try await context.complete($0) })
      XCTAssertEqual(result, .succeeded)
      XCTAssertEqual(
        try store.invocations(), [.init(attempt: attempt, occurrence: occurrence, timestamp: 99)])
      XCTAssertNil(try store.staged())
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 200), .existing(100))
    }

    func testContextDoesNotWriteWithoutSuccessfullyLoadingStore() async throws {
      struct SyntheticError: Error {}
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let context = ProbeBackgroundContext(
        attempt: UUID(), invokedAt: 99, load: { throw SyntheticError() }, timestamp: { 100 })
      let gate = ProbeCompletionGate()
      let result = await ProbeRunExecutor.run(
        gate: gate, staged: { try await context.staged() },
        recordInvocation: { try await context.recordInvocation($0) },
        complete: { try await context.complete($0) })
      XCTAssertEqual(result, .failed)
      XCTAssertEqual(try store.staged(), occurrence)
      XCTAssertTrue(try store.invocations().isEmpty)
    }

    func testTaskSessionCompletesTheFakeContextOnlyOnce() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let protected = ProbeProtectedStore(testing: store, validate: {})
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let attempt = UUID()
      let context = ProbeBackgroundContext(
        attempt: attempt, invokedAt: 99, load: { protected }, timestamp: { 100 })
      let reports = ContextReports()
      let session = ProbeTaskSession(report: { reports.append($0) })
      XCTAssertTrue(
        session.start(
          staged: { try await context.staged() },
          recordInvocation: { try await context.recordInvocation($0) },
          complete: { try await context.complete($0) }))
      await session.waitForWorker()
      session.expire()
      XCTAssertEqual(reports.recorded(), [.succeeded])
      XCTAssertEqual(
        try store.invocations(), [.init(attempt: attempt, occurrence: occurrence, timestamp: 99)])
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 200), .existing(100))
    }
  }
#endif
