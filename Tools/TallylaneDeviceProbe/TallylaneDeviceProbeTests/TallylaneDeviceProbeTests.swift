#if DEBUG
  import XCTest
  @testable import TallylaneDeviceProbe

  private actor PausedCommit {
    private var started = false
    private var didCommit = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func run() async {
      started = true
      startWaiter?.resume()
      startWaiter = nil
      await withCheckedContinuation { releaseWaiter = $0 }
      didCommit = true
    }

    func waitForStart() async {
      if started { return }
      await withCheckedContinuation { startWaiter = $0 }
    }

    func release() {
      releaseWaiter?.resume()
      releaseWaiter = nil
    }
    func completed() -> Bool { didCommit }
  }

  @MainActor
  final class TallylaneDeviceProbeTests: XCTestCase {
    func testExpirationPreventsAnotherTerminalDecision() {
      let gate = ProbeCompletionGate()
      XCTAssertFalse(gate.isFinished())
      XCTAssertEqual(gate.claim(.expired), .expired)
      XCTAssertTrue(gate.isFinished())
      XCTAssertNil(gate.claim(.succeeded))
      XCTAssertNil(gate.claim(.expired))
    }

    func testSuccessAndFailureAreTerminal() {
      for outcome in [ProbeCompletionGate.Outcome.succeeded, .failed] {
        let gate = ProbeCompletionGate()
        XCTAssertEqual(gate.claim(outcome), outcome)
        XCTAssertNil(gate.claim(.expired))
        XCTAssertNil(gate.claim(outcome))
      }
    }

    func testGateDoesNotCancelWorkAlreadyInProgress() async {
      let gate = ProbeCompletionGate()
      let commit = PausedCommit()
      let worker = Task {
        await commit.run()
        return gate.claim(.succeeded)
      }
      await commit.waitForStart()
      XCTAssertEqual(gate.claim(.expired), .expired)
      await commit.release()
      let workerResult = await worker.value
      let syntheticCommitFinished = await commit.completed()
      XCTAssertNil(workerResult)
      XCTAssertTrue(syntheticCommitFinished)
    }

    func testCompetingTerminalDecisionsHaveOneWinner() async {
      for _ in 0..<100 {
        let gate = ProbeCompletionGate()
        let outcomes = await withTaskGroup(of: ProbeCompletionGate.Outcome?.self) { group in
          for _ in 0..<10 {
            group.addTask { gate.claim(.succeeded) }
            group.addTask { gate.claim(.expired) }
          }
          var values: [ProbeCompletionGate.Outcome] = []
          for await outcome in group {
            if let outcome { values.append(outcome) }
          }
          return values
        }
        XCTAssertEqual(outcomes.count, 1)
        if let winner = outcomes.first {
          XCTAssertTrue(winner == .succeeded || winner == .expired)
        }
      }
    }
  }
#endif
