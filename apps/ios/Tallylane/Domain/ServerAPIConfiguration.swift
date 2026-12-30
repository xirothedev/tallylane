import Foundation

/// Shared configuration for authenticated Tallylane server calls.
///
/// App sign-in has not shipped yet, so Release builds stay unconfigured and show honest states;
/// Debug builds use their own endpoint and synthetic test token overrides.
nonisolated enum ServerAPIConfiguration {
  static let baseURLKey = "serverAPI.baseURL"

  static var baseURL: URL? {
    #if DEBUG
      let value =
        UserDefaults.standard.string(forKey: baseURLKey)
        ?? ProcessInfo.processInfo.environment["TALLYLANE_SERVER_API_BASE_URL"]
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

  @MainActor static func makeCache() -> ServerCache? {
    try? ServerCache.forApp()
  }
}

#if DEBUG
  /// Synthetic test-session override for Debug builds until App sign-in ships.
  nonisolated struct ServerDebugAccessTokens: AccessTokenProviding {
    func accessToken() async throws -> String {
      if let token = ProcessInfo.processInfo.environment["TALLYLANE_SERVER_TEST_ACCESS_TOKEN"],
        !token.isEmpty
      {
        return token
      }
      throw ServerRequestError.unauthorized
    }
  }
#endif
