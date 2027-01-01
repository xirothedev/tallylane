import Foundation

/// The Cloud Automation client shares the server address; a debug override may replace it, and requests use the signed-in App session.
nonisolated enum CloudAutomationConfiguration {
  static let baseURLKey = "cloudAutomation.baseURL"
  static let permissionKey = "cloudAutomation.permission"

  static var baseURL: URL? { ServerAPIConfiguration.baseURL }

  static var isConfigured: Bool { baseURL != nil }
  static var isPermitted: Bool { UserDefaults.standard.bool(forKey: permissionKey) }
  static var isAvailable: Bool { isConfigured && isPermitted }

  /// Asks the API which company would receive the text.
  ///
  /// Sends no user content.
  static func provider() async throws -> CloudAutomationProvider {
    if let baseURL, isPermitted {
      var request = URLRequest(url: baseURL.appending(path: "v1/me/cloud-ai/provider"))
      request.setValue(
        "Bearer \(try await ServerAPIConfiguration.tokens.accessToken())",
        forHTTPHeaderField: "Authorization"
      )
      let (data, response) = try await URLSession.shared.data(for: request)
      if (response as? HTTPURLResponse)?.statusCode == 200 {
        return try JSONDecoder().decode(CloudAutomationProvider.self, from: data)
      }
    }
    throw AutomationStreamError.unavailable
  }

  @MainActor static func intake() -> AutomationCloudIntake? {
    guard let baseURL, isPermitted else { return nil }
    return AutomationCloudIntake(
      events: AutomationStreamClient(
        baseURL: baseURL,
        tokens: ServerAPIConfiguration.tokens,
        transport: URLSessionAutomationTransport()
      )
    )
  }
}
