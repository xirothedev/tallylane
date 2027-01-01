import Foundation

/// Shared configuration for authenticated Tallylane server calls.
///
/// App sign-in has not shipped yet, so Release builds stay unconfigured and show honest states.
/// Debug builds use dedicated endpoint/token overrides, with the earlier Cloud Automation debug
/// endpoint and test token accepted as compatibility fallbacks.
nonisolated enum ServerAPIConfiguration {
  static let baseURLKey = "serverAPI.baseURL"
  static let baseURLEnvironmentKey = "TALLYLANE_SERVER_API_BASE_URL"
  static let tokenEnvironmentKey = "TALLYLANE_SERVER_TEST_ACCESS_TOKEN"
  private static let legacyBaseURLKey = "cloudAutomation.baseURL"
  private static let legacyBaseURLEnvironmentKey = "TALLYLANE_API_BASE_URL"
  fileprivate static let legacyTokenEnvironmentKey = "TALLYLANE_TEST_ACCESS_TOKEN"

  static var baseURL: URL? {
    #if DEBUG
      let defaults = UserDefaults.standard
      let environment = ProcessInfo.processInfo.environment
      let value =
        defaults.string(forKey: baseURLKey)
        ?? environment[baseURLEnvironmentKey]
        ?? defaults.string(forKey: legacyBaseURLKey)
        ?? environment[legacyBaseURLEnvironmentKey]
      if let value, let url = URL(string: value), url.scheme != nil, url.host != nil {
        return url
      }
    #endif
    return nil
  }

  static var isConfigured: Bool { baseURL != nil }

  @MainActor static func makeClient() -> ServerAPIClient? {
    #if DEBUG
      guard let baseURL else { return nil }
      return ServerAPIClient(
        baseURL: baseURL,
        tokens: ServerDebugAccessTokens(),
        transport: URLSessionServerAPITransport()
      )
    #else
      return nil
    #endif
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
  /// Synthetic test-session override for Debug builds until App sign-in ships.
  nonisolated struct ServerDebugAccessTokens: AccessTokenProviding {
    func accessToken() async throws -> String {
      let environment = ProcessInfo.processInfo.environment
      if let token =
        environment[ServerAPIConfiguration.tokenEnvironmentKey]
        ?? environment[ServerAPIConfiguration.legacyTokenEnvironmentKey],
        !token.isEmpty
      {
        return token
      }
      throw ServerRequestError.unauthorized
    }
  }
#endif
