#if canImport(Tallylane)
  import Foundation
  import XCTest

  @testable import Tallylane

  private final class MemorySessionStore: SessionStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var session: AppSession?
    init(_ session: AppSession?) { self.session = session }
    func load() -> AppSession? { lock.withLock { session } }
    func save(_ session: AppSession) throws { lock.withLock { self.session = session } }
    func clear() { lock.withLock { session = nil } }
  }

  private final class RecordingTransport: ServerAPITransport, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    let status: Int
    let body: String
    var requests: [URLRequest] { lock.withLock { recorded } }

    init(status: Int = 200, body: String) {
      self.status = status
      self.body = body
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      lock.withLock { recorded.append(request) }
      try await Task.sleep(for: .milliseconds(20))
      guard let url = request.url,
        let response = HTTPURLResponse(
          url: url, statusCode: status, httpVersion: nil, headerFields: nil)
      else { throw ServerAPIError.invalidResponse }
      return (Data(body.utf8), response)
    }
  }

  private let testAPIURL = URL(fileURLWithPath: "/api")

  private func session(_ access: String, expires: String) -> AppSession {
    AppSession(
      accessToken: access, refreshToken: "refresh", accessExpiresAt: expires,
      refreshExpiresAt: "2099-01-01T00:00:00.000Z")
  }

  private let renewedBody = """
    {"accessToken":"new","refreshToken":"next","accessExpiresAt":"2099-01-01T00:00:00.000Z",\
    "refreshExpiresAt":"2099-01-01T00:00:00.000Z"}
    """

  final class AppSessionTests: XCTestCase {
    private func access(_ store: MemorySessionStore, _ transport: RecordingTransport)
      -> SessionAccess
    {
      SessionAccess(store: store) {
        IdentityAPI(baseURL: testAPIURL, transport: transport)
      }
    }

    func testUsesACurrentTokenWithoutRefreshing() async throws {
      let transport = RecordingTransport(body: renewedBody)
      let store = MemorySessionStore(session("current", expires: "2099-01-01T00:00:00.000Z"))
      let token = try await access(store, transport).accessToken()
      XCTAssertEqual(token, "current")
      XCTAssertTrue(transport.requests.isEmpty)
    }

    func testConcurrentCallersShareOneRefresh() async throws {
      let transport = RecordingTransport(body: renewedBody)
      let store = MemorySessionStore(session("old", expires: "2000-01-01T00:00:00.000Z"))
      let access = access(store, transport)
      async let first = access.accessToken()
      async let second = access.accessToken()
      let tokens = try await [first, second]
      XCTAssertEqual(tokens, ["new", "new"])
      XCTAssertEqual(transport.requests.map(\.url?.path), ["/v1/sessions/refresh"])
      XCTAssertEqual(store.load()?.refreshToken, "next")
    }

    func testARejectedRefreshEndsTheSession() async {
      let store = MemorySessionStore(session("old", expires: "2000-01-01T00:00:00.000Z"))
      let access = access(store, RecordingTransport(status: 401, body: "{}"))
      do {
        _ = try await access.accessToken()
        XCTFail("expected the refresh to be rejected")
      } catch {
        XCTAssertEqual(error as? ServerRequestError, .unauthorized)
      }
      XCTAssertNil(store.load())
    }

    func testAnOfflineRefreshKeepsTheSession() async {
      let store = MemorySessionStore(session("old", expires: "2000-01-01T00:00:00.000Z"))
      let access = access(store, RecordingTransport(status: 503, body: "{}"))
      _ = try? await access.accessToken()
      XCTAssertNotNil(store.load())
    }

    func testSignInAsksToCreateTheAccountWhenMissing() async throws {
      let transport = RecordingTransport(
        body: #"{"challengeId":"c","nonce":"n","expiresAt":"2099-01-01T00:00:00.000Z"}"#)
      let api = IdentityAPI(baseURL: testAPIURL, transport: transport)
      let challenge = try await api.googleChallenge()
      XCTAssertEqual(challenge.nonce, "n")
      let body = try XCTUnwrap(transport.requests.first?.httpBody)
      XCTAssertEqual(
        try JSONDecoder().decode([String: String].self, from: body),
        ["provider": "google", "intent": "register"])
    }
  }
#endif
