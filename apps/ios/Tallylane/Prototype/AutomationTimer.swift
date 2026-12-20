import Foundation

/// Foreground wake state.
///
/// It only says when the app should look at due work; it is not a background scheduler and cannot
/// wake a suspended app.
public struct AutomationTimer: Equatable, Sendable {
  /// Whether the app is in the foreground or suspended.
  public enum Mode: Equatable, Sendable {
    case active
    case suspended
  }

  /// Mode.
  public private(set) var mode: Mode = .active
  /// Scheduled Wake.
  public private(set) var scheduledWake: Date?

  /// Creates a value.
  public init() {}

  /// Arm.
  @discardableResult
  public mutating func arm(nextDueAt: Date?, now: Date) -> Date? {
    guard mode == .active, let nextDueAt else {
      scheduledWake = nil
      return nil
    }
    scheduledWake = max(nextDueAt, now)
    return scheduledWake
  }

  /// Suspend.
  public mutating func suspend() {
    mode = .suspended
    scheduledWake = nil
  }

  /// Resume.
  @discardableResult
  public mutating func resume(nextDueAt: Date?, now: Date) -> Date? {
    mode = .active
    return arm(nextDueAt: nextDueAt, now: now)
  }

  /// Is Due.
  public func isDue(at now: Date) -> Bool {
    guard let scheduledWake else { return false }
    return scheduledWake <= now
  }
}
