#if os(iOS) && DEBUG
  import BackgroundTasks
  import Dispatch
  import Foundation

  /// Unconnected system adapter.
  ///
  /// Calling `request` may submit a system request; it must only be reached through an explicit
  /// user test action.
  nonisolated enum ProbeSystemScheduler {
    enum SubmissionError: Error { case unavailable }
    typealias VoidContinuation = CheckedContinuation<Void, Error>
    static let identifier = "dev.xirothedev.TallylaneDeviceProbe.refresh"

    static func request(
      through coordinator: ProbeCoordinator, occurrence: UUID, registrationSucceeded: Bool
    ) async -> ProbeSchedulingPolicy.Outcome {
      guard registrationSucceeded else { return .registrationFailed }
      return await coordinator.request(
        occurrence: occurrence,
        hasPending: { await hasPending() },
        submit: { try await submit() })
    }

    /// Read-only observation; it is immediately stale and cannot make a later submission safe or
    /// prove an invocation is not already running.
    static func hasPending() async -> Bool {
      await withCheckedContinuation { continuation in
        BGTaskScheduler.shared.getPendingTaskRequests { requests in
          continuation.resume(returning: requests.contains { $0.identifier == identifier })
        }
      }
    }

    private static func submit() async throws {
      try await withCheckedThrowingContinuation { (continuation: VoidContinuation) in
        // The iOS 27 SDK says the submission call must not run on the main thread.
        DispatchQueue.global(qos: .utility).async {
          let request = BGAppRefreshTaskRequest(identifier: identifier)
          BGTaskScheduler.shared.submitTaskRequest(request) { error in
            if error == nil {
              continuation.resume()
            } else {
              continuation.resume(throwing: SubmissionError.unavailable)
            }
          }
        }
      }
    }
  }
#endif
