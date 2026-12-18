import Foundation

/// The Cloud Automation client is configured outside the app bundle: the API
/// base URL is a debug override, and the access token is supplied by the test
/// harness until App sign-in ships.
nonisolated enum CloudAutomationConfiguration {
  /// The provider id disclosed in the request consent. The API validates it.
  static let provider = "subq"
  static let baseURLKey = "cloudAutomation.baseURL"

  static var baseURL: URL? {
    if let value = UserDefaults.standard.string(forKey: baseURLKey),
      let url = URL(string: value)
    {
      return url
    }
    #if DEBUG
      if let value = ProcessInfo.processInfo.environment["TALLYLANE_API_BASE_URL"],
        let url = URL(string: value)
      {
        return url
      }
    #endif
    return nil
  }

  static var isConfigured: Bool { baseURL != nil }

  @MainActor static func intake() -> AutomationCloudIntake? {
    guard let baseURL else { return nil }
    return AutomationCloudIntake(
      events: AutomationStreamClient(
        baseURL: baseURL,
        tokens: TestAccessTokens(),
        transport: URLSessionAutomationTransport()
      )
    )
  }
}

nonisolated struct TestAccessTokens: AccessTokenProviding {
  func accessToken() async throws -> String {
    #if DEBUG
      if let token = ProcessInfo.processInfo.environment["TALLYLANE_TEST_ACCESS_TOKEN"],
        !token.isEmpty
      {
        return token
      }
    #endif
    throw AutomationStreamError.unauthorized
  }
}
