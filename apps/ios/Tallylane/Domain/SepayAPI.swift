import Foundation

nonisolated enum SepayConnectionStatus: String, Codable, Equatable, Sendable {
  case active
  case revoked
}

nonisolated struct SepayConnection: Identifiable, Codable, Equatable, Sendable {
  let id: UUID
  let label: String
  let status: SepayConnectionStatus
  let createdAt: Date
  let rotatedAt: Date?
  let revokedAt: Date?
  let lastWebhookAt: Date?
}

nonisolated struct SepayConnectionList: Decodable, Equatable, Sendable {
  let connections: [SepayConnection]
}

nonisolated struct SepayConnectionCredentials: Codable, Equatable, Sendable {
  let connection: SepayConnection
  let webhookURL: URL
  let apiKey: String

  enum CodingKeys: String, CodingKey {
    case connection
    case webhookURL = "webhookUrl"
    case apiKey
  }
}

nonisolated enum SepayTransactionDirection: String, Codable, Equatable, Sendable {
  case incoming = "in"
  case outgoing = "out"
}

nonisolated struct SepayTransaction: Identifiable, Codable, Equatable, Sendable {
  let id: UUID
  let provider: String
  let providerTransactionId: String
  let bankCode: String?
  let accountNumber: String?
  let subAccount: String?
  let referenceCode: String?
  let content: String?
  let description: String?
  let direction: SepayTransactionDirection?
  let amountMinorUnits: String?
  let accumulatedMinorUnits: String?
  let currency: String?
  let occurredAt: String?
  let possibleDuplicate: Bool
  let possibleDuplicateOfId: UUID?
  let receivedAt: Date

  var sourceLabel: String {
    provider == "sepay" ? "SePay" : provider
  }

  var amountMinorUnitsValue: Int64? {
    amountMinorUnits.flatMap(Int64.init)
  }

  var displayTitle: String {
    let raw = content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !raw.isEmpty { return raw }
    let detail = description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !detail.isEmpty { return detail }
    return providerTransactionId
  }

  func displayAmount(locale: Locale) -> String {
    let currency = currency ?? "VND"
    guard let minorUnits = amountMinorUnitsValue else {
      return amountMinorUnits.map { "\($0) \(currency)" } ?? "\(currency)"
    }
    let signed = direction == .outgoing ? -minorUnits : minorUnits
    return MinorUnitText.string(minorUnits: signed, currencyCode: currency, locale: locale)
  }

  var displayDate: String? {
    occurredAt ?? receivedAt.formatted(date: .abbreviated, time: .shortened)
  }
}

nonisolated struct SepayFeedPage: Decodable, Equatable, Sendable {
  let items: [SepayTransaction]
  let next: String?
}

/// Authenticated client for the server-side SePay connection and transaction endpoints.
nonisolated struct SepayAPIClient: Sendable {
  let api: ServerAPIClient

  func listConnections() async throws -> [SepayConnection] {
    let response = try await api.decode(
      SepayConnectionList.self,
      method: "GET",
      path: "v1/me/sepay/connections"
    )
    return response.connections
  }

  func createConnection(label: String?) async throws -> SepayConnectionCredentials {
    let body = try ServerJSON.encode(
      CreateConnectionBody(label: normalizedLabel(label)))
    return try await api.decode(
      SepayConnectionCredentials.self,
      method: "POST",
      path: "v1/me/sepay/connections",
      body: body
    )
  }

  func rotateConnection(id: UUID) async throws -> SepayConnectionCredentials {
    let body = try ServerJSON.encode(EmptyBody())
    return try await api.decode(
      SepayConnectionCredentials.self,
      method: "POST",
      path: "v1/me/sepay/connections/\(id.uuidString.lowercased())/rotate",
      body: body
    )
  }

  func revokeConnection(id: UUID) async throws {
    _ = try await api.perform(
      method: "DELETE",
      path: "v1/me/sepay/connections/\(id.uuidString.lowercased())"
    )
  }

  func transactions(cursor: String? = nil, limit: Int = 100) async throws -> SepayFeedPage {
    var query = [URLQueryItem(name: "limit", value: String(min(max(limit, 1), 100)))]
    if let cursor {
      query.append(URLQueryItem(name: "cursor", value: cursor))
    }
    return try await api.decode(
      SepayFeedPage.self,
      method: "GET",
      path: "v1/me/transactions",
      queryItems: query
    )
  }
}

nonisolated private struct CreateConnectionBody: Encodable {
  let label: String?
}

nonisolated private struct EmptyBody: Encodable {}

nonisolated private func normalizedLabel(_ label: String?) -> String? {
  guard
    let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines),
    !trimmed.isEmpty
  else {
    return nil
  }
  return trimmed
}
