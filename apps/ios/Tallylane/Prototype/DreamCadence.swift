import Foundation

/// At most one dreaming pass per local day, and only while the app is idle.
///
/// It records cadence only: a dream's outputs are findings and memory candidates, never approvals
/// or financial facts.
public struct DreamCadence: Equatable, Sendable {
  /// Time of the last completed dreaming pass, if any.
  public private(set) var lastDreamAt: Date?

  /// Creates a value.
  public init(lastDreamAt: Date? = nil) {
    self.lastDreamAt = lastDreamAt
  }

  /// Is Due.
  public func isDue(now: Date, isIdle: Bool, calendar: Calendar) -> Bool {
    guard isIdle else { return false }
    guard let lastDreamAt else { return true }
    return !calendar.isDate(lastDreamAt, inSameDayAs: now)
  }

  /// Record Dream.
  public mutating func recordDream(at now: Date) {
    lastDreamAt = now
  }
}
