#if DEBUG
  import Foundation

  /// Serializes the terminal decision for one diagnostic invocation.
  ///
  /// This is not a durable claim and does not itself call the operating system.
  nonisolated final class ProbeCompletionGate: @unchecked Sendable {
    enum Outcome: Equatable, Sendable {
      case succeeded, failed, expired
    }

    private let lock = NSLock()
    private var outcome: Outcome?

    /// Returns an outcome only to the caller that wins the terminal decision.
    ///
    /// No database work or callback runs under this lock. This gate does not cancel an operation
    /// that was already in progress when expiration won.
    func claim(_ proposed: Outcome) -> Outcome? {
      lock.lock()
      defer { lock.unlock() }
      guard outcome == nil else { return nil }
      outcome = proposed
      return outcome
    }

    func isFinished() -> Bool {
      lock.lock()
      defer { lock.unlock() }
      return outcome != nil
    }
  }
#endif
