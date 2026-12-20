#if DEBUG
  import Foundation

  /// An unconnected synthetic task session.
  ///
  /// Its completion callback is called only by the winner of the terminal decision. Cancellation is
  /// cooperative.
  nonisolated final class ProbeTaskSession: @unchecked Sendable {
    private let lock = NSLock()
    private let gate = ProbeCompletionGate()
    private let report: @Sendable (ProbeCompletionGate.Outcome) -> Void
    private var started = false
    private var worker: Task<Void, Never>?

    init(report: @escaping @Sendable (ProbeCompletionGate.Outcome) -> Void) {
      self.report = report
    }

    @discardableResult
    func start(
      staged: @escaping @Sendable () async throws -> UUID?,
      recordInvocation: @escaping @Sendable (UUID) async throws -> Void,
      complete: @escaping @Sendable (UUID) async throws -> Void
    ) -> Bool {
      lock.lock()
      defer { lock.unlock() }
      guard !started, !gate.isFinished() else { return false }
      started = true
      let gate = self.gate
      let report = self.report
      worker = Task.detached {
        let outcome = await ProbeRunExecutor.run(
          gate: gate, staged: staged, recordInvocation: recordInvocation, complete: complete)
        if let outcome { report(outcome) }
      }
      return true
    }

    func expire() {
      guard let outcome = gate.claim(.expired) else { return }
      lock.lock()
      let current = worker
      lock.unlock()
      current?.cancel()
      report(outcome)
    }

    /// Wait only in tests or foreground diagnostics, never in an expiry handler.
    func waitForWorker() async {
      let current = workerSnapshot()
      await current?.value
    }

    private func workerSnapshot() -> Task<Void, Never>? {
      lock.lock()
      defer { lock.unlock() }
      return worker
    }
  }
#endif
