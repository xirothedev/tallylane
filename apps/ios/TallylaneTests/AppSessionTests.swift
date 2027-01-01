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

  private let testAPIURL = URL(fileURLWithPath: "/")

  private func session(_ access: String, expires: String) -> AppSession {
    AppSession(
      accessToken: access, refreshToken: "refresh", accessExpiresAt: expires,
      refreshExpiresAt: "2099-01-01T00:00:00.000Z")
  }

  private let renewedBody = """
    {"accessToken":"new","refreshToken":"next","accessExpiresAt":"2099-01-01T00:00:00.000Z",\
    "refreshExpiresAt":"2099-01-01T00:00:00.000Z"}
    """

  /// Answers the three deletion calls; `confirmStatus` stands in for the server's verdict.
  private final class DeletionTransport: ServerAPITransport, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    let confirmStatus: Int
    var requests: [URLRequest] { lock.withLock { recorded } }

    let deletionState: String

    init(confirmStatus: Int, deletionState: String = "awaiting_confirmation") {
      self.confirmStatus = confirmStatus
      self.deletionState = deletionState
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      lock.withLock { recorded.append(request) }
      guard let url = request.url else { throw ServerAPIError.invalidResponse }
      let confirming = url.path.hasSuffix("/confirm")
      let reading = request.httpMethod == "GET"
      let body =
        reading
        ? #"{"status":"\#(deletionState)"}"#
        : url.path.hasSuffix("/challenges")
          ? #"{"challengeId":"challenge","nonce":"nonce"}"#
          : #"{"id":"request","receipt":"receipt"}"#
      guard
        let response = HTTPURLResponse(
          url: url, statusCode: confirming ? confirmStatus : reading ? 200 : 201, httpVersion: nil,
          headerFields: nil)
      else { throw ServerAPIError.invalidResponse }
      return (Data(body.utf8), response)
    }
  }

  final class AppSessionTests: XCTestCase {
    func testDeletingTheAccountSignsTheNonceAndApprovesThePreparedRequest() async throws {
      let transport = DeletionTransport(confirmStatus: 202)
      let api = IdentityAPI(baseURL: testAPIURL, transport: transport)

      try await api.deleteAccount(accessToken: "access") { nonce in "proof-for-\(nonce)" }

      XCTAssertEqual(
        transport.requests.compactMap(\.url?.path),
        [
          "/v1/me/deletion-requests", "/v1/me/auth/challenges",
          "/v1/me/deletion-requests/request/confirm",
        ])
      XCTAssertTrue(
        transport.requests.allSatisfy {
          $0.value(forHTTPHeaderField: "Authorization") == "Bearer access"
        })
      let approval = try XCTUnwrap(transport.requests.last?.httpBody)
      let fields = try XCTUnwrap(
        JSONSerialization.jsonObject(with: approval) as? [String: Any])
      XCTAssertEqual(fields["proof"] as? String, "proof-for-nonce")
      XCTAssertEqual(fields["approved"] as? Bool, true)
    }

    func testALostConfirmationReplyIsRecoveredWithTheReceipt() async throws {
      let transport = DeletionTransport(confirmStatus: 500, deletionState: "completed")
      let api = IdentityAPI(baseURL: testAPIURL, transport: transport)

      try await api.deleteAccount(accessToken: "access") { _ in "proof" }

      XCTAssertEqual(
        transport.requests.last?.value(forHTTPHeaderField: "Authorization"), "Bearer receipt")
    }

    func testAnotherGoogleAccountCannotConfirmTheDeletion() async {
      let api = IdentityAPI(
        baseURL: testAPIURL, transport: DeletionTransport(confirmStatus: 401))

      do {
        try await api.deleteAccount(accessToken: "access") { _ in "proof" }
        XCTFail("Expected the server's refusal")
      } catch {
        XCTAssertEqual(error as? ServerAPIError, .unauthorized)
      }
    }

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
