#if os(iOS) && DEBUG
  import Foundation

  nonisolated struct ProbeSnapshot: Sendable {
    struct Observation: Identifiable, Sendable {
      let id: UUID
      let invokedAt: Int64
      let completedAt: Int64?
    }

    let hasStagedIntent: Bool
    let observations: [Observation]

    static func read(from store: ProbeProtectedStore) throws -> ProbeSnapshot {
      // A snapshot is an observation, not authorization to schedule or discard.
      let snapshot = try store.snapshot()
      let observations = snapshot.observations.map { observation in
        Observation(
          id: observation.invocation.attempt, invokedAt: observation.invocation.timestamp,
          completedAt: observation.result)
      }
      return ProbeSnapshot(hasStagedIntent: snapshot.staged != nil, observations: observations)
    }
  }
#endif
