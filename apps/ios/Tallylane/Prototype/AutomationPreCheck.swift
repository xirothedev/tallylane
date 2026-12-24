import Foundation

/// What the deterministic pre-check knows about the sources of one Automation.
public struct AutomationSourceVersion: Equatable, Sendable {
  /// Last Successful Run At.
  public let lastSuccessfulRunAt: Date?
  /// Latest Source Change At.
  public let latestSourceChangeAt: Date?

  /// Creates a value.
  public init(lastSuccessfulRunAt: Date?, latestSourceChangeAt: Date?) {
    self.lastSuccessfulRunAt = lastSuccessfulRunAt
    self.latestSourceChangeAt = latestSourceChangeAt
  }
}

/// Decides whether a run needs the model at all.
///
/// It fails open: missing history or an unknown source time proceeds rather than silently skipping
/// work.
public enum AutomationPreChecker {
  /// Returns whether source data changed since the last successful run.
  public static func dataChanged(_ source: AutomationSourceVersion) -> AutomationPreCheck {
    guard let lastSuccess = source.lastSuccessfulRunAt else { return .proceed }
    guard let latest = source.latestSourceChangeAt else { return .proceed }
    guard latest > lastSuccess else { return .skip(.dataUnchanged) }
    return .proceed
  }
}
