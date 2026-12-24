#if DEBUG
  import Foundation

  nonisolated protocol ProbeIntentStore: Sendable {
    func stage(_ occurrence: UUID) throws -> Bool
  }

  extension ProbeStore: ProbeIntentStore {}
  #if os(iOS)
    extension ProbeProtectedStore: ProbeIntentStore {}
  #endif

  /// Connects only the synthetic store and supplied fake scheduler operations.
  ///
  /// It does not locate protected storage or call any operating-system API.
  actor ProbeCoordinator {
    private enum StageError: Error { case existingIntent }
    private let store: any ProbeIntentStore
    private let policy = ProbeSchedulingPolicy()

    /// Test-only seam.
    ///
    /// App integration must use the protected adapter.
    init(testing store: ProbeStore) { self.store = store }

    #if os(iOS)
      init(protectedStore: ProbeProtectedStore) { self.store = protectedStore }
    #endif

    func enable() async { await policy.enable() }
    func disable() async { await policy.disable() }
    func acknowledgeReview() async -> Bool { await policy.acknowledgeReview() }

    func request(
      occurrence: UUID,
      hasPending: @Sendable () async throws -> Bool,
      submit: @Sendable () async throws -> Void
    ) async -> ProbeSchedulingPolicy.Outcome {
      let store = self.store
      return await policy.request(hasPending: hasPending) {
        try Task.checkCancellation()
        guard try store.stage(occurrence) else { throw StageError.existingIntent }
        // If cancellation occurs here, keep the intent for explicit review.
        try Task.checkCancellation()
        try await submit()
      }
    }
  }
#endif
