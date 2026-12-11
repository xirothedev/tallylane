#if DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  private actor SubmissionObserver {
    private var count = 0
    private var intentAtSubmission: UUID?
    func record(_ intent: UUID?) {
      count += 1
      intentAtSubmission = intent
    }
    func values() -> (Int, UUID?) { (count, intentAtSubmission) }
  }

  #if os(iOS)
    private nonisolated final class PostStageFailure: @unchecked Sendable {
      enum Failure: Error { case synthetic }
      private let lock = NSLock()
      private var calls = 0
      func validate() throws {
        lock.lock()
        defer { lock.unlock() }
        calls += 1
        if calls == 2 { throw Failure.synthetic }
      }
    }
  #endif

  @MainActor
  final class ProbeCoordinatorTests: XCTestCase {
    func testDisabledAndExistingSystemRequestDoNotStageAnything() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeCoordinator(testing: store)
      let observer = SubmissionObserver()
      let disabled = await coordinator.request(
        occurrence: UUID(), hasPending: { false }, submit: { await observer.record(nil) })
      XCTAssertEqual(disabled, .disabled)
      await coordinator.enable()
      let pending = await coordinator.request(
        occurrence: UUID(), hasPending: { true }, submit: { await observer.record(nil) })
      XCTAssertEqual(pending, .pending)
      XCTAssertNil(try store.staged())
      let values = await observer.values()
      XCTAssertEqual(values.0, 0)
    }

    func testIntentIsCommittedBeforeSubmission() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeCoordinator(testing: store)
      let observer = SubmissionObserver()
      let occurrence = UUID()
      await coordinator.enable()
      let result = await coordinator.request(
        occurrence: occurrence, hasPending: { false },
        submit: { await observer.record(try store.staged()) })
      XCTAssertEqual(result, .accepted)
      let values = await observer.values()
      XCTAssertEqual(values.0, 1)
      XCTAssertEqual(values.1, occurrence)
      XCTAssertEqual(try store.staged(), occurrence)
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 1), .inserted)
    }

    func testUncertainSubmissionPreservesIntentAndBlocksFreshCoordinator() async throws {
      struct SyntheticError: Error {}
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let first = ProbeCoordinator(testing: store)
      let occurrence = UUID()
      await first.enable()
      let outcome = await first.request(
        occurrence: occurrence, hasPending: { false }, submit: { throw SyntheticError() })
      XCTAssertEqual(outcome, .submissionUnknown)
      XCTAssertEqual(try store.staged(), occurrence)

      // A new coordinator models only loss of in-memory policy, not process death.
      let restarted = ProbeCoordinator(testing: store)
      let observer = SubmissionObserver()
      await restarted.enable()
      let retry = await restarted.request(
        occurrence: UUID(), hasPending: { false }, submit: { await observer.record(nil) })
      XCTAssertEqual(retry, .submissionUnknown)
      XCTAssertEqual(try store.staged(), occurrence)
      let values = await observer.values()
      XCTAssertEqual(values.0, 0)
    }

    func testExecutorRecordsSyntheticInvocationBeforeCompletion() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let occurrence = UUID()
      let attempt = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let gate = ProbeCompletionGate()
      let outcome = await ProbeRunExecutor.run(
        gate: gate,
        staged: { try store.staged() },
        recordInvocation: { id in
          _ = try store.recordInvocation(.init(attempt: attempt, occurrence: id, timestamp: 100))
        },
        complete: { id in
          _ = try store.completeStaged(id, marker: 101)
        })
      XCTAssertEqual(outcome, .succeeded)
      XCTAssertNil(try store.staged())
      XCTAssertEqual(
        try store.invocations(), [.init(attempt: attempt, occurrence: occurrence, timestamp: 100)])
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 102), .existing(101))
    }

    #if os(iOS)
      func testPostStageValidationFailureNeverCallsSubmit() async throws {
        let store = try ProbeStore(queue: DatabaseQueue(), create: true)
        let validator = PostStageFailure()
        let protected = ProbeProtectedStore(testing: store, validate: { try validator.validate() })
        let coordinator = ProbeCoordinator(protectedStore: protected)
        let observer = SubmissionObserver()
        let occurrence = UUID()
        await coordinator.enable()
        let result = await coordinator.request(
          occurrence: occurrence, hasPending: { false }, submit: { await observer.record(nil) })
        XCTAssertEqual(result, .submissionUnknown)
        XCTAssertEqual(try store.staged(), occurrence)
        let values = await observer.values()
        XCTAssertEqual(values.0, 0)
      }
    #endif
  }
#endif
