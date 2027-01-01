import Foundation

/// Errors surfaced by authenticated Tallylane API requests.
nonisolated enum ServerAPIError: Error, Equatable, Sendable {
  case unauthorized
  case unavailable
  case notFound
  case conflict
  case quotaExceeded
  case invalidResponse
  case http(Int)
}

/// UI-facing request error shared by account-data and SePay models.
nonisolated enum ServerRequestError: Error, Equatable, Sendable {
  case notConfigured
  case unauthorized
  case unavailable
  case conflict
  case notFound
  case quotaExceeded
  case invalidResponse
  case failed

  init(_ error: any Error) {
    guard let apiError = error as? ServerAPIError else {
      self = .failed
      return
    }
    switch apiError {
    case .unauthorized: self = .unauthorized
    case .unavailable: self = .unavailable
    case .conflict: self = .conflict
    case .notFound: self = .notFound
    case .quotaExceeded: self = .quotaExceeded
    case .invalidResponse: self = .invalidResponse
    case .http: self = .failed
    }
  }

  /// Localization key for the user-facing error message.
  var messageKey: String {
    switch self {
    case .notConfigured: "server.error.notConfigured"
    case .unauthorized: "server.error.unauthorized"
    case .unavailable: "server.error.unavailable"
    case .conflict: "server.error.conflict"
    case .notFound: "server.error.notFound"
    case .quotaExceeded: "server.error.quotaExceeded"
    case .invalidResponse: "server.error.invalidResponse"
    case .failed: "server.error.failed"
    }
  }
}

/// Sends one URL request and returns its body and response metadata.
nonisolated protocol ServerAPITransport: Sendable {
  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// URLSession-backed transport used by the app outside tests.
nonisolated struct URLSessionServerAPITransport: ServerAPITransport {
  var session: URLSession = .shared

  func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    do {
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse else {
        throw ServerAPIError.invalidResponse
      }
      return (data, http)
    } catch let error as ServerAPIError {
      throw error
    } catch {
      // Leaving a screen cancels its request; that says nothing about the server.
      if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
      throw ServerAPIError.unavailable
    }
  }
}

/// JSON coding shared by authenticated API payloads and the durable cache.
nonisolated enum ServerJSON {
  private static let decoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let container = try decoder.singleValueContainer()
      let raw = try container.decode(String.self)
      guard let date = parseDate(raw) else {
        throw DecodingError.dataCorruptedError(
          in: container, debugDescription: "Invalid ISO8601 date")
      }
      return date
    }
    return decoder
  }()

  private static let encoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .custom { date, encoder in
      var container = encoder.singleValueContainer()
      try container.encode(fractionalSeconds.string(from: date))
    }
    return encoder
  }()

  // Formatters are safe to share between threads once configured, and these never change.
  nonisolated(unsafe) private static let fractionalSeconds: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()
  nonisolated(unsafe) private static let wholeSeconds: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter
  }()

  static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    try decoder.decode(type, from: data)
  }

  static func encode<T: Encodable>(_ value: T) throws -> Data {
    try encoder.encode(value)
  }

  static func parseDate(_ raw: String) -> Date? {
    fractionalSeconds.date(from: raw) ?? wholeSeconds.date(from: raw)
  }
}

/// Shared query construction for paginated server endpoints.
nonisolated enum ServerQuery {
  static func paginated(cursor: String?, limit: Int) -> [URLQueryItem] {
    var items = [URLQueryItem(name: "limit", value: String(min(max(limit, 1), 100)))]
    if let cursor {
      items.append(URLQueryItem(name: "cursor", value: cursor))
    }
    return items
  }
}

/// Authenticated JSON client for account-scoped Tallylane API routes.
///
/// The client never stores tokens itself; a token provider supplies the current App session token.
nonisolated struct ServerAPIClient: Sendable {
  let baseURL: URL
  let tokens: any AccessTokenProviding
  let transport: any ServerAPITransport

  init(
    baseURL: URL,
    tokens: any AccessTokenProviding,
    transport: any ServerAPITransport = URLSessionServerAPITransport()
  ) {
    self.baseURL = baseURL
    self.tokens = tokens
    self.transport = transport
  }

  private func accessToken() async throws -> String {
    do {
      return try await tokens.accessToken()
    } catch {
      if Task.isCancelled || error is CancellationError { throw CancellationError() }
      throw ServerAPIError.unauthorized
    }
  }

  func perform(
    method: String,
    path: String,
    queryItems: [URLQueryItem] = [],
    body: Data? = nil,
    headers: [String: String] = [:]
  ) async throws -> Data {
    var components = URLComponents(
      url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
    if !queryItems.isEmpty {
      components?.queryItems = queryItems
    }
    guard let url = components?.url else { throw ServerAPIError.invalidResponse }
    let accessToken = try await accessToken()
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    if body != nil {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    for (name, value) in headers {
      request.setValue(value, forHTTPHeaderField: name)
    }
    request.httpBody = body
    let (data, response) = try await transport.send(request)
    guard 200..<300 ~= response.statusCode else { throw Self.failure(response.statusCode, data) }
    return data
  }

  private static func failure(_ status: Int, _ body: Data) -> ServerAPIError {
    struct Failure: Decodable { let code: String }
    if status == 403,
      (try? JSONDecoder().decode(Failure.self, from: body))?.code == "QUOTA_EXCEEDED"
    {
      return .quotaExceeded
    }
    return switch status {
    case 401: .unauthorized
    case 404: .notFound
    case 409: .conflict
    case 503: .unavailable
    default: .http(status)
    }
  }

  func decode<Response: Decodable>(
    _ type: Response.Type = Response.self,
    method: String,
    path: String,
    queryItems: [URLQueryItem] = [],
    body: Data? = nil,
    headers: [String: String] = [:]
  ) async throws -> Response {
    let data = try await perform(
      method: method, path: path, queryItems: queryItems, body: body, headers: headers)
    do {
      return try ServerJSON.decode(type, from: data)
    } catch {
      throw ServerAPIError.invalidResponse
    }
  }
}
