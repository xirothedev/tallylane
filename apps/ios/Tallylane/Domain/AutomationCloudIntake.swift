import Foundation
import Observation

nonisolated enum AutomationCloudIntakeState: Equatable, Sendable {
  case idle
  case sending
  case streaming(CloudAutomationPreview)
  case completed(CloudAutomationReply)
  case failed

  /// The state after one streamed event.
  ///
  /// The final reply always replaces a preview.
  func applying(_ event: CloudAutomationStreamEvent) -> Self {
    switch event {
    case .partial(let preview): .streaming(preview)
    case .final(let reply): .completed(reply)
    case .error: .failed
    }
  }
}

/// Drives one Cloud Automation request.
///
/// The caller owns the task so it can cancel it.
@Observable
@MainActor
final class AutomationCloudIntake {
  private(set) var state: AutomationCloudIntakeState = .idle
  private let events: any AutomationEventStreaming

  init(events: any AutomationEventStreaming) {
    self.events = events
  }

  func submit(_ request: CloudAutomationRequest) async {
    state = .sending
    do {
      for try await event in events.events(request) {
        if Task.isCancelled { return }
        state = state.applying(event)
        switch state {
        case .completed, .failed: return
        case .idle, .sending, .streaming: continue
        }
      }
      if Task.isCancelled { return }
      state = .failed
    } catch {
      if Task.isCancelled { return }
      state = .failed
    }
  }

  func reset() {
    state = .idle
  }
}
