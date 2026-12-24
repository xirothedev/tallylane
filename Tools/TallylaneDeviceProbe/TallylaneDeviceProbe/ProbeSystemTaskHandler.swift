#if os(iOS) && DEBUG
  import BackgroundTasks
  import Foundation
  import OSLog

  /// Owns the system callback while a single synthetic invocation is active.
  ///
  /// The session arbitrates one completion; no database work runs in expiry.
  nonisolated private final class ProbeSystemCompletion: @unchecked Sendable {
    private let task: BGTask
    private let logger = Logger(
      subsystem: "dev.xirothedev.TallylaneDeviceProbe", category: "background")

    init(task: BGTask) { self.task = task }

    func report(_ outcome: ProbeCompletionGate.Outcome) {
      task.setTaskCompleted(success: outcome == .succeeded)
      switch outcome {
      case .succeeded: logger.notice("Synthetic background task completed.")
      case .failed: logger.notice("Synthetic background task failed.")
      case .expired: logger.notice("Synthetic background task expired.")
      }
    }
  }

  nonisolated enum ProbeSystemTaskHandler {
    private static let logger = Logger(
      subsystem: "dev.xirothedev.TallylaneDeviceProbe", category: "background")

    static func handle(_ task: BGTask) {
      guard task is BGAppRefreshTask else {
        task.setTaskCompleted(success: false)
        return
      }
      guard let invokedAt = Int64(exactly: Date().timeIntervalSince1970.rounded(.down)) else {
        task.setTaskCompleted(success: false)
        return
      }
      let completion = ProbeSystemCompletion(task: task)
      let context = ProbeBackgroundContext.live(attempt: UUID(), invokedAt: invokedAt)
      let session = ProbeTaskSession(report: { completion.report($0) })
      task.expirationHandler = { session.expire() }
      // Static messages only: no paths, SQL, notification content, or values.
      logger.notice("Synthetic background task invoked.")
      session.start(
        staged: { try await context.staged() },
        recordInvocation: { try await context.recordInvocation($0) },
        complete: { try await context.complete($0) })
    }
  }
#endif
