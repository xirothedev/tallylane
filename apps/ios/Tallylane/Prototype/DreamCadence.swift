import Foundation

/// At most one dreaming pass per local day, and only while the app is idle.
/// It records cadence only: a dream's outputs are findings and memory candidates,
/// never approvals or financial facts.
public struct DreamCadence: Equatable, Sendable {
  public private(set) var lastDreamAt: Date?

  public init(lastDreamAt: Date? = nil) {
    self.lastDreamAt = lastDreamAt
  }

  public func isDue(now: Date, isIdle: Bool, calendar: Calendar) -> Bool {
    guard isIdle else { return false }
    guard let lastDreamAt else { return true }
    return !calendar.isDate(lastDreamAt, inSameDayAs: now)
  }

  public mutating func recordDream(at now: Date) {
    lastDreamAt = now
  }
}
