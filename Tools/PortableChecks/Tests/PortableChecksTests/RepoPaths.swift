import Foundation

enum RepoPaths {
  /// The repository root, computed from this source file's location.
  static let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // PortableChecksTests
    .deletingLastPathComponent()  // Tests
    .deletingLastPathComponent()  // PortableChecks
    .deletingLastPathComponent()  // Tools
    .deletingLastPathComponent()  // repository root

  /// Resolves an iOS app path that may live under `apps/ios` in a monorepo checkout
  /// or at the repository root in the flat layout the Linux CI container mounts.
  static func iosPath(_ relative: String) -> URL {
    let candidates = [
      root.appendingPathComponent("apps/ios").appendingPathComponent(relative),
      root.appendingPathComponent(relative),
    ]
    return candidates.first { FileManager.default.fileExists(atPath: $0.path) } ?? candidates[0]
  }
}
