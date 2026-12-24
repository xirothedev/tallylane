import Foundation

/// The Cloud Automation client is configured outside the app bundle: the API base URL is a debug
/// override, and the access token is supplied by the test harness until App sign-in ships.
nonisolated enum CloudAutomationConfiguration {
  /// The provider id disclosed in the request consent.
  ///
  /// The API validates it.
  static let provider = "subq"
  static let baseURLKey = "cloudAutomation.baseURL"
  static let permissionKey = "cloudAutomation.permission"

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
  static var isPermitted: Bool { UserDefaults.standard.bool(forKey: permissionKey) }
  static var isAvailable: Bool { isConfigured && isPermitted }

  @MainActor static func intake() -> AutomationCloudIntake? {
    #if DEBUG
      guard let baseURL, isPermitted else { return nil }
      return AutomationCloudIntake(
        events: AutomationStreamClient(
          baseURL: baseURL,
          tokens: DebugAccessTokens(),
          transport: URLSessionAutomationTransport()
        )
      )
    #else
      return nil
    #endif
  }
}

#if DEBUG
  nonisolated struct DebugAccessTokens: AccessTokenProviding {
    func accessToken() async throws -> String {
      if let token = ProcessInfo.processInfo.environment["TALLYLANE_TEST_ACCESS_TOKEN"],
        !token.isEmpty
      {
        return token
      }
      throw AutomationStreamError.unauthorized
    }
  }
#endif
