#if DEBUG
  import Foundation
  @testable import TallylaneDeviceProbe
  import XCTest

  private actor FakeRunWork {
    enum Failure: Error { case synthetic }
    private let occurrence: UUID?
    private let failCompletion: Bool
    private let failRecord: Bool
    private var reads = 0
    private var records = 0
    private var completions = 0

    init(occurrence: UUID?, failCompletion: Bool = false, failRecord: Bool = false) {
      self.occurrence = occurrence
      self.failCompletion = failCompletion
      self.failRecord = failRecord
    }
    func record(_ id: UUID) throws {
      guard id == occurrence else { throw Failure.synthetic }
      records += 1
      if failRecord { throw Failure.synthetic }
    }

    func staged() -> UUID? {
      reads += 1
      return occurrence
    }
    func complete(_ id: UUID) throws {
      guard id == occurrence else { throw Failure.synthetic }
      completions += 1
      if failCompletion { throw Failure.synthetic }
    }
    struct Counts: Equatable {
      var reads: Int
      var records: Int
      var completions: Int
    }

    func counts() -> Counts {
      Counts(reads: reads, records: records, completions: completions)
    }
  }

  private actor PausedRunCommit {
    private var started = false
    private var completed = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func run() async {
      started = true
      startWaiter?.resume()
      startWaiter = nil
      await withCheckedContinuation { releaseWaiter = $0 }
      completed = true
    }
    func waitForStart() async {
      if started { return }
      await withCheckedContinuation { startWaiter = $0 }
    }
    func release() {
      releaseWaiter?.resume()
      releaseWaiter = nil
    }
    func didComplete() -> Bool { completed }
  }

  @MainActor
  final class ProbeRunExecutorTests: XCTestCase {
    func testExpiredBeforeStartDoesNotOpenStore() async {
      let gate = ProbeCompletionGate()
      let work = FakeRunWork(occurrence: UUID())
      XCTAssertEqual(gate.claim(.expired), .expired)
      let result = await ProbeRunExecutor.run(
        gate: gate, staged: { await work.staged() },
        recordInvocation: { try await work.record($0) }, complete: { try await work.complete($0) })
      XCTAssertNil(result)
      let counts = await work.counts()
      XCTAssertEqual(counts.reads, 0)
      XCTAssertEqual(counts.records, 0)
      XCTAssertEqual(counts.completions, 0)
    }

    func testMissingIntentFailsWithoutCompleting() async {
      let gate = ProbeCompletionGate()
      let work = FakeRunWork(occurrence: nil)
      let result = await ProbeRunExecutor.run(
        gate: gate, staged: { await work.staged() },
        recordInvocation: { try await work.record($0) }, complete: { try await work.complete($0) })
      XCTAssertEqual(result, .failed)
      let counts = await work.counts()
      XCTAssertEqual(counts.reads, 1)
      XCTAssertEqual(counts.records, 0)
      XCTAssertEqual(counts.completions, 0)
    }

    func testSuccessAndFailureProduceOneTerminalDecision() async {
      for fail in [false, true] {
        let gate = ProbeCompletionGate()
        let work = FakeRunWork(occurrence: UUID(), failCompletion: fail)
        let result = await ProbeRunExecutor.run(
          gate: gate, staged: { await work.staged() },
          recordInvocation: { try await work.record($0) }, complete: { try await work.complete($0) }
        )
        XCTAssertEqual(result, fail ? .failed : .succeeded)
        XCTAssertNil(gate.claim(.expired))
        let repeated = await ProbeRunExecutor.run(
          gate: gate, staged: { await work.staged() },
          recordInvocation: { try await work.record($0) }, complete: { try await work.complete($0) }
        )
        XCTAssertNil(repeated)
        let counts = await work.counts()
        XCTAssertEqual(counts.records, 1)
        XCTAssertEqual(counts.completions, 1)
      }
    }

    func testFailedInvocationRecordingDoesNotComplete() async {
      let gate = ProbeCompletionGate()
      let work = FakeRunWork(occurrence: UUID(), failRecord: true)
      let result = await ProbeRunExecutor.run(
        gate: gate, staged: { await work.staged() },
        recordInvocation: { try await work.record($0) }, complete: { try await work.complete($0) })
      XCTAssertEqual(result, .failed)
      let counts = await work.counts()
      XCTAssertEqual(counts.records, 1)
      XCTAssertEqual(counts.completions, 0)
    }

    func testExpirationDuringCommitCanLeaveAnUncertainResult() async {
      let gate = ProbeCompletionGate()
      let work = PausedRunCommit()
      let occurrence = UUID()
      let worker = Task {
        await ProbeRunExecutor.run(
          gate: gate, staged: { occurrence }, recordInvocation: { _ in },
          complete: { _ in await work.run() })
      }
      await work.waitForStart()
      XCTAssertEqual(gate.claim(.expired), .expired)
      await work.release()
      let outcome = await worker.value
      let committed = await work.didComplete()
      XCTAssertNil(outcome)
      XCTAssertTrue(committed)
    }
  }
#endif
