import Foundation

/// Earlier builds kept bank notifications forwarded by Shortcuts as raw text on the device.
///
/// That intake is gone, so nothing can review or delete them any more: remove them.
enum RetiredNotificationCaptures {
  static func remove(from base: URL = .applicationSupportDirectory) {
    try? FileManager.default.removeItem(
      at: base.appending(path: "PendingCaptures", directoryHint: .isDirectory))
  }
}
