import Foundation

/// The Cloud Automation client shares the server address; a debug override may replace it, and requests use the signed-in App session.
nonisolated enum CloudAutomationConfiguration {
  /// The provider id disclosed in the request consent.
  ///
  /// The API validates it.
  static let provider = "subq"
  static let baseURLKey = "cloudAutomation.baseURL"
  static let permissionKey = "cloudAutomation.permission"

  static var baseURL: URL? { ServerAPIConfiguration.baseURL }

  static var isConfigured: Bool { baseURL != nil }
  static var isPermitted: Bool { UserDefaults.standard.bool(forKey: permissionKey) }
  static var isAvailable: Bool { isConfigured && isPermitted }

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
