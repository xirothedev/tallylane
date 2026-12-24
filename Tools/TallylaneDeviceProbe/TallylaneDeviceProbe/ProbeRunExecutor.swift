#if DEBUG
  import Foundation

  /// An unconnected synthetic execution experiment.
  ///
  /// Expiration owns its own terminal decision; work already committing may still complete
  /// afterward.
  nonisolated enum ProbeRunExecutor {
    static func run(
      gate: ProbeCompletionGate,
      staged: @Sendable () async throws -> UUID?,
      recordInvocation: @Sendable (UUID) async throws -> Void,
      complete: @Sendable (UUID) async throws -> Void
    ) async -> ProbeCompletionGate.Outcome? {
      guard !gate.isFinished() else { return nil }
      do {
        try Task.checkCancellation()
        guard let occurrence = try await staged() else { return gate.claim(.failed) }
        guard !gate.isFinished() else { return nil }
        try Task.checkCancellation()
        try await recordInvocation(occurrence)
        guard !gate.isFinished() else { return nil }
        try Task.checkCancellation()
        try await complete(occurrence)
        return gate.claim(.succeeded)
      } catch {
        // Do not reveal errors, paths or SQL. An expiry that already won is final.
        return gate.claim(.failed)
      }
    }
  }
#endif
