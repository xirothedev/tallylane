import Foundation
import Security

/// The Tallylane session issued by the server after a provider sign-in.
nonisolated struct AppSession: Codable, Equatable, Sendable {
  let accessToken: String
  let refreshToken: String
  let accessExpiresAt: String
  let refreshExpiresAt: String

  /// True when the access token is about to expire or its expiry cannot be read.
  func needsRefresh(at now: Date = Date(), leeway: TimeInterval = 60) -> Bool {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let expiry = formatter.date(from: accessExpiresAt) else { return true }
    return expiry.timeIntervalSince(now) <= leeway
  }
}

/// A one-use server challenge whose nonce the provider must sign.
nonisolated struct SignInChallenge: Decodable, Equatable, Sendable {
  let challengeId: String
  let nonce: String
}

/// The unauthenticated identity routes plus session logout.
nonisolated struct IdentityAPI: Sendable {
  let baseURL: URL
  var transport: any ServerAPITransport = URLSessionServerAPITransport()

  /// Asks for a challenge that creates the account on first use and signs in afterwards.
  func googleChallenge() async throws -> SignInChallenge {
    try await post("/v1/auth/challenges", body: ["provider": "google", "intent": "register"])
  }

  func exchange(challengeID: String, proof: String) async throws -> AppSession {
    try await post("/v1/auth/exchange", body: ["challengeId": challengeID, "proof": proof])
  }

  func refresh(_ refreshToken: String) async throws -> AppSession {
    try await post("/v1/sessions/refresh", body: ["refreshToken": refreshToken])
  }

  func logout(accessToken: String) async throws {
    var request = URLRequest(url: baseURL.appending(path: "/v1/sessions/current"))
    request.httpMethod = "DELETE"
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    _ = try await send(request)
  }

  /// Deletes the App account.
  ///
  /// `proof` must return a fresh Google ID token for the given nonce. The receipt is kept in
  /// `pending` until the outcome is known.
  func deleteAccount(
    accessToken: String, pending: any PendingDeletionStoring,
    proof: @MainActor (String) async throws -> String
  ) async throws {
    struct Approval: Encodable {
      let challengeId: String
      let proof: String
      let approved = true
    }
    struct Status: Decodable { let id: String }
    let prepared: PendingDeletion = try await post(
      "/v1/me/deletion-requests", body: ["replace": true], accessToken: accessToken)
    let challenge: SignInChallenge = try await post(
      "/v1/me/auth/challenges",
      body: ["provider": "google", "intent": "deletion_confirm", "targetId": prepared.id],
      accessToken: accessToken)
    let token = try await proof(challenge.nonce)
    try pending.save(prepared)
    do {
      let _: Status = try await post(
        "/v1/me/deletion-requests/\(prepared.id)/confirm",
        body: Approval(challengeId: challenge.challengeId, proof: token),
        accessToken: accessToken)
    } catch {
      // The server may have committed and the reply been lost; the receipt still reads the status.
      switch await isDeletionConfirmed(prepared) {
      case true?: break
      case false?:
        pending.clear()
        if error as? ServerAPIError == .unauthorized { throw AccountDeletionError.proofRejected }
        throw error
      case nil:
        throw AccountDeletionError.outcomeUnknown
      }
    }
    pending.clear()
  }

  /// Nil when the server cannot be asked.
  func isDeletionConfirmed(_ deletion: PendingDeletion) async -> Bool? {
    struct Status: Decodable { let status: String }
    var request = URLRequest(
      url: baseURL.appending(path: "/v1/deletion-requests/\(deletion.id)"))
    request.setValue("Bearer \(deletion.receipt)", forHTTPHeaderField: "Authorization")
    do {
      let found = try JSONDecoder().decode(Status.self, from: await send(request))
      return found.status != "awaiting_confirmation"
    } catch ServerAPIError.unauthorized {
      // The receipt expired or its request was replaced; waiting longer cannot answer.
      return false
    } catch {
      return nil
    }
  }

  private func post<Response: Decodable>(
    _ path: String, body: some Encodable, accessToken: String? = nil
  ) async throws -> Response {
    var request = URLRequest(url: baseURL.appending(path: path))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let accessToken {
      request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    }
    request.httpBody = try JSONEncoder().encode(body)
    let data = try await send(request)
    do {
      return try JSONDecoder().decode(Response.self, from: data)
    } catch {
      throw ServerAPIError.invalidResponse
    }
  }

  private func send(_ request: URLRequest) async throws -> Data {
    let (data, response) = try await transport.send(request)
    switch response.statusCode {
    case 200..<300: return data
    case 401: throw ServerAPIError.unauthorized
    case 503: throw ServerAPIError.unavailable
    default: throw ServerAPIError.http(response.statusCode)
    }
  }
}

/// A deletion whose outcome the App has not learned yet.
nonisolated struct PendingDeletion: Codable, Equatable, Sendable {
  let id: String
  let receipt: String
}

nonisolated enum AccountDeletionError: Error, Equatable {
  case proofRejected
  case outcomeUnknown
}

nonisolated protocol PendingDeletionStoring: Sendable {
  func load() -> PendingDeletion?
  func save(_ deletion: PendingDeletion) throws
  func clear()
}

/// The receipt reads the deletion status without a session, so it stays in the Keychain.
nonisolated struct KeychainDeletionStore: PendingDeletionStoring {
  private let item = KeychainItem(service: "dev.xirothedev.tallylane.deletion")

  func load() -> PendingDeletion? { item.load() }
  func save(_ deletion: PendingDeletion) throws { try item.save(deletion) }
  func clear() { item.clear() }
}

nonisolated protocol SessionStoring: Sendable {
  func load() -> AppSession?
  func save(_ session: AppSession) throws
  func clear()
}

/// One JSON value in the device Keychain, never in preferences or files.
nonisolated struct KeychainItem: Sendable {
  let service: String

  private var query: [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
  }

  func load<Value: Decodable>() -> Value? {
    var request = query
    request[kSecReturnData as String] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return nil }
    return try? JSONDecoder().decode(Value.self, from: data)
  }

  func save(_ value: some Encodable) throws {
    clear()
    var item = query
    item[kSecValueData as String] = try JSONEncoder().encode(value)
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let status = SecItemAdd(item as CFDictionary, nil)
    guard status == errSecSuccess else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
  }

  func clear() {
    SecItemDelete(query as CFDictionary)
  }
}

/// Keeps the session in the device Keychain.
nonisolated struct KeychainSessionStore: SessionStoring {
  var service = "dev.xirothedev.tallylane.session"

  private var item: KeychainItem { KeychainItem(service: service) }

  func load() -> AppSession? { item.load() }
  func save(_ session: AppSession) throws { try item.save(session) }
  func clear() { item.clear() }
}

extension Notification.Name {
  /// Posted when the server no longer accepts the stored session.
  nonisolated static let appSessionEnded = Notification.Name("tallylane.appSessionEnded")
}

/// Hands out a current access token, refreshing once for all concurrent callers.
actor SessionAccess: AccessTokenProviding {
  private let store: any SessionStoring
  private let api: @Sendable () -> IdentityAPI?
  private var refreshing: Task<AppSession, any Error>?

  init(store: any SessionStoring, api: @escaping @Sendable () -> IdentityAPI?) {
    self.store = store
    self.api = api
  }

  func accessToken() async throws -> String {
    guard let session = store.load() else { throw ServerRequestError.unauthorized }
    if !session.needsRefresh() { return session.accessToken }
    if let refreshing { return try await refreshing.value.accessToken }
    guard let api = api() else { throw ServerRequestError.notConfigured }
    let task = Task { try await api.refresh(session.refreshToken) }
    refreshing = task
    defer { refreshing = nil }
    do {
      let renewed = try await task.value
      // A sign-out during the refresh must not bring the session back.
      guard store.load() != nil else { throw ServerRequestError.unauthorized }
      try store.save(renewed)
      return renewed.accessToken
    } catch ServerAPIError.unauthorized {
      store.clear()
      NotificationCenter.default.post(name: .appSessionEnded, object: nil)
      throw ServerRequestError.unauthorized
    }
  }
}
