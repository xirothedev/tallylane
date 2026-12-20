#if DEBUG
  import Foundation

  /// An unconnected policy experiment.
  ///
  /// It never invokes iOS APIs itself or persists intent; callers must not treat it as crash-safe
  /// scheduling.
  actor ProbeSchedulingPolicy {
    enum Outcome: Equatable, Sendable {
      case disabled, busy, reviewRequired, registrationFailed, pending, queryFailed, accepted,
        submissionUnknown
    }

    private var enabled = false
    private var inFlight = false
    private var needsReview = false
    private var generation = UUID()

    func enable() { enabled = true }
    func disable() {
      enabled = false
      generation = UUID()
    }

    /// A manual action only.
    ///
    /// A later request still checks the system first.
    func acknowledgeReview() -> Bool {
      guard !inFlight else { return false }
      needsReview = false
      return true
    }

    func request(
      hasPending: @Sendable () async throws -> Bool,
      submit: @Sendable () async throws -> Void
    ) async -> Outcome {
      guard enabled else { return .disabled }
      guard !inFlight else { return .busy }
      guard !needsReview else { return .reviewRequired }
      inFlight = true
      let requestGeneration = generation
      defer { inFlight = false }

      let pending: Bool
      do {
        pending = try await hasPending()
      } catch {
        needsReview = true
        return .queryFailed
      }
      guard enabled, generation == requestGeneration else { return .disabled }
      if pending {
        needsReview = true
        return .pending
      }
      // No await separates the final opt-in check from beginning submission.
      // Once submission starts, disabling cannot retract it or prove failure.
      do {
        try await submit()
        needsReview = true
        return .accepted
      } catch {
        needsReview = true
        return .submissionUnknown
      }
    }
  }
#endif
