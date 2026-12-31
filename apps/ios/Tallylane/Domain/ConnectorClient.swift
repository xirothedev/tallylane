import Foundation

nonisolated struct ConnectorLink: Decodable, Equatable, Identifiable, Sendable {
  enum Status: String, Decodable, Sendable {
    case unlinked, unavailable, linked
  }

  let id: String
  let kind: String
  let status: Status
  let scopes: [String]
}

nonisolated struct ConnectorList: Decodable, Equatable, Sendable {
  let connectors: [ConnectorLink]
}

nonisolated struct ConnectorSkill: Decodable, Equatable, Identifiable, Sendable {
  let id: String
  let connectorId: String
  let title: String
}

nonisolated struct ConnectorSkillList: Decodable, Equatable, Sendable {
  let skills: [ConnectorSkill]
}

nonisolated struct ConnectorConsent: Encodable, Equatable, Sendable {
  let approved: Bool
  let disclosure: String

  static let link = ConnectorConsent(approved: true, disclosure: "connector-link-v1")
}

nonisolated struct ConnectorAuthorization: Decodable, Equatable, Sendable {
  let authorizationUrl: URL
  let expiresAt: String
}

nonisolated enum ConnectorClientError: Error, Equatable {
  case unavailable, unauthorized, invalid
}

/// Loads connector and skill status from the Tallylane API.
///
/// Tokens stay on the server. The client never stores provider credentials.
nonisolated struct ConnectorClient: Sendable {
  let baseURL: URL
  let tokens: any AccessTokenProviding
  var session: URLSession = .shared

  func list() async throws -> ConnectorList {
    try await get("/v1/me/connectors")
  }

  func skills() async throws -> ConnectorSkillList {
    try await get("/v1/me/skills")
  }

  func link(_ id: String) async throws -> ConnectorLink {
    try await post("/v1/me/connectors/\(id)/link", body: ConnectorConsent.link)
  }

  /// Starts the server-owned browser OAuth flow for providers that require it.
  func authorizationURL(_ id: String) async throws -> URL {
    let authorization: ConnectorAuthorization = try await post(
      "/v1/me/connectors/\(id)/authorization", body: ConnectorConsent.link)
    return authorization.authorizationUrl
  }

  func revoke(_ id: String) async throws -> ConnectorLink {
    try await post("/v1/me/connectors/\(id)/revoke", body: Optional<ConnectorConsent>.none)
  }

  private func get<T: Decodable>(_ path: String) async throws -> T {
    try await send(path, method: "GET", body: Optional<ConnectorConsent>.none)
  }

  private func post<T: Decodable>(_ path: String, body: ConnectorConsent?) async throws -> T {
    try await send(path, method: "POST", body: body)
  }

  private func send<T: Decodable>(_ path: String, method: String, body: ConnectorConsent?)
    async throws -> T
  {
    guard let url = URL(string: path, relativeTo: baseURL) else {
      throw ConnectorClientError.invalid
    }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    do {
      let token = try await tokens.accessToken()
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    } catch {
      throw ConnectorClientError.unauthorized
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw ConnectorClientError.invalid }
    switch http.statusCode {
    case 200: return try JSONDecoder().decode(T.self, from: data)
    case 401: throw ConnectorClientError.unauthorized
    case 503: throw ConnectorClientError.unavailable
    default: throw ConnectorClientError.invalid
    }
  }
}

extension CloudAutomationConfiguration {
  @MainActor static func connectors() -> ConnectorClient? {
    #if DEBUG
      guard let baseURL else { return nil }
      return ConnectorClient(baseURL: baseURL, tokens: DebugAccessTokens())
    #else
      return nil
    #endif
  }
}
