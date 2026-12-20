import Foundation

struct AppAccountProfile: Codable, Equatable {
  enum SignInMethod: String, Codable, Hashable {
    case apple, google

    var title: String {
      switch self {
      case .apple: "Apple"
      case .google: "Google"
      }
    }
  }

  let displayName: String
  let email: String?
  let methods: [SignInMethod]
}

/// A cache of verified registration fields.
///
/// The registration flow owns writes and must clear this cache when its identity is unlinked or
/// deleted.
struct AppAccountProfileCache {
  let directory: URL
  private var file: URL { directory.appending(path: "profile.json") }

  static let local = Self(
    directory: URL.applicationSupportDirectory.appending(
      path: "AccountProfile", directoryHint: .isDirectory))

  func load() -> AppAccountProfile? {
    guard let data = try? Data(contentsOf: file) else { return nil }
    return try? JSONDecoder().decode(AppAccountProfile.self, from: data)
  }

  func save(_ profile: AppAccountProfile) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var excluded = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try excluded.setResourceValues(values)
    try JSONEncoder().encode(profile).write(to: file, options: [.atomic, .completeFileProtection])
  }

  func clear() throws {
    guard FileManager.default.fileExists(atPath: file.path) else { return }
    try FileManager.default.removeItem(at: file)
  }

  static func forSettings() -> Self {
    #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-prototype-account-demo") {
        let sample = Self(directory: URL.cachesDirectory.appending(path: "SampleAccountProfile"))
        if sample.load() == nil {
          try? sample.save(
            AppAccountProfile(
              displayName: "Minh An", email: "minh.an@example.com", methods: [.apple, .google]))
        }
        return sample
      }
    #endif
    return .local
  }
}
