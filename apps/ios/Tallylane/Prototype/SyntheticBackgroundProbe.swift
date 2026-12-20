#if DEBUG
  import Foundation

  /// A session-only diagnostic state machine.
  ///
  /// It never schedules system work, accesses the ledger, sends notifications, or performs
  /// financial actions.
  actor SyntheticBackgroundProbe {
    struct Attempt: Equatable, Sendable {
      fileprivate let occurrence: UUID
      fileprivate let token: UUID
    }

    enum Start: Equatable, Sendable {
      case disabled, alreadyRunning, alreadyCompleted
      case started(Attempt)
    }

    private var enabled = false
    private var running: [UUID: Attempt] = [:]
    private var completed: Set<UUID> = []

    /// Enabling the diagnostic does not start or schedule any work.
    func enable() { enabled = true }

    /// Invalidate active attempts without forgetting completed occurrences.
    func disable() {
      enabled = false
      running.removeAll()
    }

    func start(occurrence: UUID) -> Start {
      guard enabled else { return .disabled }
      guard !completed.contains(occurrence) else { return .alreadyCompleted }
      guard running[occurrence] == nil else { return .alreadyRunning }
      let attempt = Attempt(occurrence: occurrence, token: UUID())
      running[occurrence] = attempt
      return .started(attempt)
    }

    /// Returns true only for the first accepted completion of the active attempt.
    func complete(_ attempt: Attempt) -> Bool {
      guard enabled, running[attempt.occurrence] == attempt else { return false }
      running.removeValue(forKey: attempt.occurrence)
      return completed.insert(attempt.occurrence).inserted
    }

    /// Ignore stale expiration callbacks from an earlier attempt.
    func expire(_ attempt: Attempt) {
      guard running[attempt.occurrence] == attempt else { return }
      running.removeValue(forKey: attempt.occurrence)
    }

    func completedCount() -> Int { completed.count }
  }
#endif
