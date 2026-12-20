#if DEBUG
  import Foundation

  nonisolated protocol ProbeSubmissionClaiming: Sendable {
    func claim(_ id: UUID) throws -> Bool
  }

  extension ProbeSubmissionLedger: ProbeSubmissionClaiming {}
  #if os(iOS)
    extension ProbeProtectedClaim: ProbeSubmissionClaiming {}
  #endif

  /// Synthetic fake-only composition.
  ///
  /// No production or system scheduler is connected: the durable claim alone cannot guard external
  /// submitters.
  actor ProbeOneShotCoordinator {
    enum Outcome: Equatable {
      case alreadyClaimed, pending, accepted, unknown
    }

    private let ledger: any ProbeSubmissionClaiming
    private let store: any ProbeIntentStore

    init(testing ledger: ProbeSubmissionLedger, store: ProbeStore) {
      self.ledger = ledger
      self.store = store
    }

    #if os(iOS)
      init(testing claim: ProbeProtectedClaim, store: ProbeProtectedStore) {
        self.ledger = claim
        self.store = store
      }
    #endif

    func request(
      id: UUID,
      hasPending: @Sendable () async throws -> Bool,
      submit: @Sendable () async throws -> Void
    ) async -> Outcome {
      do {
        try Task.checkCancellation()
        guard try ledger.claim(id) else { return .alreadyClaimed }
        try Task.checkCancellation()
        if try await hasPending() { return .pending }
        try Task.checkCancellation()
        guard try store.stage(id) else { return .unknown }
        try Task.checkCancellation()
        try await submit()
        return .accepted
      } catch {
        // A failed operation can have committed. Never retry automatically.
        return .unknown
      }
    }
  }
#endif
