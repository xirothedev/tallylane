import Foundation
import Testing

@testable import Tallylane

// The stub protocol keeps its response in a static, so these tests cannot overlap.
@Suite(.serialized)
struct ConnectorClientTests {
  @Test func decodesUnavailableConnectorsAndEmptySkills() throws {
    let connectors = try JSONDecoder().decode(
      ConnectorList.self,
      from: Data(
        """
        {"connectors":[{"id":"context7","kind":"mcp","status":"unavailable",
        "scopes":["docs.read"]}]}
        """.utf8))
    #expect(connectors.connectors.first?.status == .unavailable)
    let skills = try JSONDecoder().decode(
      ConnectorSkillList.self, from: Data(#"{"skills":[]}"#.utf8))
    #expect(skills.skills.isEmpty)
  }

  @Test func listsConnectorsThroughTheStubbedTransport() async throws {
    let client = ConnectorClient(
      baseURL: URL(string: "http://127.0.0.1:3000")!,
      tokens: StaticTokens("session-token"),
      session: stubbedSession(
        status: 200,
        body: """
          {"connectors":[{"id":"context7","kind":"mcp","status":"unavailable",
          "scopes":["docs.read"]}]}
          """
      ))
    let listed = try await client.list()
    #expect(listed.connectors.map(\.id) == ["context7"])
    #expect(
      StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization")
        == "Bearer session-token")
  }

  @Test func startsBrowserAuthorizationThroughTheStubbedTransport() async throws {
    let client = ConnectorClient(
      baseURL: URL(string: "http://127.0.0.1:3000")!,
      tokens: StaticTokens("session-token"),
      session: stubbedSession(
        status: 200,
        body: """
          {"authorizationUrl":"https://accounts.google.com/o/oauth2/v2/auth?client_id=test",
          "expiresAt":"2026-12-30T15:00:00.000Z"}
          """))
    let url = try await client.authorizationURL("google-drive")
    #expect(url.host == "accounts.google.com")
    let request = try #require(StubURLProtocol.lastRequest)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/v1/me/connectors/google-drive/authorization")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-token")
  }

  @Test func keepsThePathPrefixOfTheBaseAddress() async throws {
    let client = ConnectorClient(
      baseURL: try #require(URL(string: "https://web.tallylane.test/api")),
      tokens: StaticTokens("session-token"),
      session: stubbedSession(status: 200, body: #"{"connectors":[]}"#))
    _ = try await client.list()
    #expect(
      StubURLProtocol.lastRequest?.url?.absoluteString
        == "https://web.tallylane.test/api/v1/me/connectors")
  }

  @Test func mapsUnauthorizedAndUnavailableResponses() async {
    let signedOut = ConnectorClient(
      baseURL: URL(string: "http://127.0.0.1:3000")!,
      tokens: StaticTokens("session-token"),
      session: stubbedSession(status: 401, body: "{}"))
    await #expect(throws: ConnectorClientError.unauthorized) { try await signedOut.list() }

    let unavailable = ConnectorClient(
      baseURL: URL(string: "http://127.0.0.1:3000")!,
      tokens: StaticTokens("session-token"),
      session: stubbedSession(status: 503, body: "{}"))
    await #expect(throws: ConnectorClientError.unavailable) {
      try await unavailable.link("context7")
    }
  }

  private func stubbedSession(status: Int, body: String) -> URLSession {
    guard let url = URL(string: "http://127.0.0.1:3000"),
      let response = HTTPURLResponse(
        url: url, statusCode: status, httpVersion: nil,
        headerFields: ["Content-Type": "application/json"])
    else {
      preconditionFailure("stub response could not be built")
    }
    StubURLProtocol.response = (response, Data(body.utf8))
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: configuration)
  }

  private struct StaticTokens: AccessTokenProviding {
    let value: String
    init(_ value: String) { self.value = value }
    func accessToken() async throws -> String { value }
  }

  private final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var response: (HTTPURLResponse, Data)?
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
      Self.lastRequest = request
      guard let (response, data) = Self.response else { return }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
  }
}
