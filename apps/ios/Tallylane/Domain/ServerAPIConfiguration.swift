import Foundation

/// Shared configuration for authenticated Tallylane server calls.
///
/// App sign-in has not shipped yet, so Release builds stay unconfigured and show honest states;
/// Debug builds borrow the same API endpoint and test token overrides as Cloud Automation.
nonisolated enum ServerAPIConfiguration {
  static let baseURLKey = "cloudAutomation.baseURL"

  static var baseURL: URL? {
    #if DEBUG
      let value =
        UserDefaults.standard.string(forKey: baseURLKey)
        ?? ProcessInfo.processInfo.environment["TALLYLANE_API_BASE_URL"]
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
        tokens: DebugAccessTokens(),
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
