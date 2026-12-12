import Foundation

/// Whether a batch may send one generic, amount-free system notification.
/// The caller sends at most one per batch, so the only cross-batch cap is per day.
/// Draft reminders keep their separate weekly policy and never count here.
public enum ProactiveNotificationPolicy {
  public static let dailyLimit = 3

  public static func shouldNotify(batchFindings: Int, sentToday: Int) -> Bool {
    batchFindings > 0 && sentToday < dailyLimit
  }
}
