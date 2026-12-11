import Foundation

/// Whether a batch may send one generic, amount-free system notification.
/// The caller sends at most one per batch, so the cap is per day.
public enum ProactiveNotificationPolicy {
  public static let dailyLimit = 3

  public static func shouldNotify(findings: Int, sentToday: Int) -> Bool {
    findings > 0 && sentToday < dailyLimit
  }
}
