import Foundation

/// Shared configuration for authenticated Tallylane server calls.
///
/// The API address comes from the `TallylaneAPIBaseURL` Info.plist entry. Debug builds may override
/// it, and may supply a synthetic access token instead of a signed-in session.
nonisolated enum ServerAPIConfiguration {
  static let baseURLKey = "serverAPI.baseURL"
  static let baseURLEnvironmentKey = "TALLYLANE_SERVER_API_BASE_URL"
  static let tokenEnvironmentKey = "TALLYLANE_SERVER_TEST_ACCESS_TOKEN"
  private static let legacyBaseURLKey = "cloudAutomation.baseURL"
  private static let legacyBaseURLEnvironmentKey = "TALLYLANE_API_BASE_URL"
  fileprivate static let legacyTokenEnvironmentKey = "TALLYLANE_TEST_ACCESS_TOKEN"

  static var baseURL: URL? {
    var value = Bundle.main.object(forInfoDictionaryKey: "TallylaneAPIBaseURL") as? String
    #if DEBUG
      let defaults = UserDefaults.standard
      let environment = ProcessInfo.processInfo.environment
      value =
        defaults.string(forKey: baseURLKey)
        ?? environment[baseURLEnvironmentKey]
        ?? defaults.string(forKey: legacyBaseURLKey)
        ?? environment[legacyBaseURLEnvironmentKey]
        ?? value
    #endif
    if let value, let url = URL(string: value), url.scheme != nil, url.host != nil {
      return url
    }
    return nil
  }

  static var isConfigured: Bool { baseURL != nil }

  static let session = SessionAccess(store: KeychainSessionStore()) {
    baseURL.map { IdentityAPI(baseURL: $0) }
  }

  /// The signed-in session, unless a Debug test run supplies its own token.
  static var tokens: any AccessTokenProviding {
    #if DEBUG
      let environment = ProcessInfo.processInfo.environment
      if let token = environment[tokenEnvironmentKey] ?? environment[legacyTokenEnvironmentKey],
        !token.isEmpty
      {
        return FixedAccessToken(value: token)
      }
    #endif
    return session
  }

  @MainActor static func makeClient() -> ServerAPIClient? {
    guard let baseURL else { return nil }
    return ServerAPIClient(
      baseURL: baseURL, tokens: tokens, transport: URLSessionServerAPITransport())
  }

  @MainActor private static var openedCache: ServerCache?

  /// One database connection for the whole app.
  ///
  /// A failed open is retried on the next call.
  @MainActor static func sharedCache() -> ServerCache? {
    if openedCache == nil { openedCache = try? ServerCache.forApp() }
    return openedCache
  }
}

#if DEBUG
  nonisolated struct FixedAccessToken: AccessTokenProviding {
    let value: String
    func accessToken() async throws -> String { value }
  }
#endif
