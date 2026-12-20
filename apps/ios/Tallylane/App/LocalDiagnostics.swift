import Foundation
import Observation

/// Counts only fixed event kinds in memory.
///
/// No API accepts a payload or identifier.
@Observable
final class LocalDiagnostics {
  enum Event: Hashable {
    case appActive
    case destinationShown(AppDestination)
    case agentOpened
    case automationModelAvailable
    case automationModelUnavailable
    case automationIntakeQuestion
    case automationIntakeDraft
    case automationIntakeFailed
    case taskCreated
    case taskEdited
    case taskDeleted
    case taskSaveFailed
    case transactionRecorded
    case transactionEdited
    case transactionDraftSaved
    case transactionDraftDeleted
    case transactionDeleted
    case transactionStorageFailed
    case inboxStateChanged
    case mainHistoryCleared
    case captureListLoaded
    case captureListDamaged
    case captureListFailed
    case captureDeleted
    case capturesDeleted
    case captureDeleteFailed
  }

  private static let preferenceKey = "localDiagnostics.enabled"
  @ObservationIgnored private let preferences: UserDefaults
  @ObservationIgnored private(set) var counts: [Event: Int] = [:]
  private(set) var isEnabled: Bool

  init(preferences: UserDefaults = .standard) {
    self.preferences = preferences
    isEnabled = preferences.bool(forKey: Self.preferenceKey)
  }

  func setEnabled(_ enabled: Bool) {
    isEnabled = enabled
    preferences.set(enabled, forKey: Self.preferenceKey)
    if !enabled { counts.removeAll() }
  }

  func record(_ event: Event) {
    guard isEnabled, counts[event, default: 0] < Int.max else { return }
    counts[event, default: 0] += 1
  }
}
