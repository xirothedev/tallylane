import Foundation

/// A JSON value that can round-trip arbitrary account-data payloads through the API and cache.
nonisolated enum JSONValue: Codable, Equatable, Sendable {
  case string(String)
  case number(Decimal)
  case bool(Bool)
  case null
  case array([JSONValue])
  case object([String: JSONValue])

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Decimal.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else if let value = try? container.decode([String: JSONValue].self) {
      self = .object(value)
    } else {
      throw DecodingError.dataCorruptedError(
        in: container, debugDescription: "Unsupported JSON value")
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value):
      try container.encode(value)
    case .number(let value):
      try container.encode(value)
    case .bool(let value):
      try container.encode(value)
    case .null:
      try container.encodeNil()
    case .array(let value):
      try container.encode(value)
    case .object(let value):
      try container.encode(value)
    }
  }
}

typealias AccountDataPayload = [String: JSONValue]

nonisolated enum AccountDataType: String, CaseIterable, Codable, Equatable, Sendable {
  case work
  case inbox
  case chat
  case automation
  case memory
  case artifact

  /// Localization key for the kind name.
  var titleKey: String {
    switch self {
    case .work: "accountData.kind.work"
    case .inbox: "accountData.kind.inbox"
    case .chat: "accountData.kind.chat"
    case .automation: "accountData.kind.automation"
    case .memory: "accountData.kind.memory"
    case .artifact: "accountData.kind.artifact"
    }
  }
}

nonisolated struct AccountDataRecord: Identifiable, Codable, Equatable, Sendable {
  let id: UUID
  let kind: AccountDataType
  let revision: Int
  let payload: AccountDataPayload
  let createdAt: Date
  let updatedAt: Date
  let deletedAt: Date?
}

nonisolated struct AccountDataRecordList: Decodable, Equatable, Sendable {
  let records: [AccountDataRecord]
}

nonisolated struct AccountDataChange: Decodable, Equatable, Sendable {
  let seq: String
  let record: AccountDataRecord
}

nonisolated struct AccountDataFeed: Decodable, Equatable, Sendable {
  let changes: [AccountDataChange]
  let next: String?
}

/// Authenticated client for the server-first Work/Inbox/Chat/Automation/Memory/Artifact store.
nonisolated struct AccountDataAPIClient: Sendable {
  let api: ServerAPIClient

  func list(kind: AccountDataType? = nil) async throws -> [AccountDataRecord] {
    let query = kind.map { [URLQueryItem(name: "kind", value: $0.rawValue)] } ?? []
    let response = try await api.decode(
      AccountDataRecordList.self,
      method: "GET",
      path: "v1/me/account-data",
      queryItems: query
    )
    return response.records
  }

  func feed(
    cursor: String? = nil,
    kind: AccountDataType? = nil,
    limit: Int = 100
  ) async throws -> AccountDataFeed {
    var query = [URLQueryItem(name: "limit", value: String(min(max(limit, 1), 100)))]
    if let cursor {
      query.append(URLQueryItem(name: "cursor", value: cursor))
    }
    if let kind {
      query.append(URLQueryItem(name: "kind", value: kind.rawValue))
    }
    return try await api.decode(
      AccountDataFeed.self,
      method: "GET",
      path: "v1/me/account-data/changes",
      queryItems: query
    )
  }

  func create(kind: AccountDataType, payload: AccountDataPayload) async throws
    -> AccountDataRecord
  {
    let body = try ServerJSON.encode(CreateRecordBody(kind: kind, payload: payload))
    return try await api.decode(
      AccountDataRecord.self,
      method: "POST",
      path: "v1/me/account-data",
      body: body
    )
  }

  func update(
    kind: AccountDataType,
    id: UUID,
    baseRevision: Int,
    payload: AccountDataPayload
  ) async throws -> AccountDataRecord {
    let body = try ServerJSON.encode(
      UpdateRecordBody(baseRevision: baseRevision, payload: payload))
    return try await api.decode(
      AccountDataRecord.self,
      method: "PUT",
      path: "v1/me/account-data/\(kind.rawValue)/\(id.uuidString.lowercased())",
      body: body
    )
  }

  func delete(kind: AccountDataType, id: UUID, baseRevision: Int) async throws {
    _ = try await api.perform(
      method: "DELETE",
      path: "v1/me/account-data/\(kind.rawValue)/\(id.uuidString.lowercased())",
      headers: ["X-Base-Revision": String(baseRevision)]
    )
  }
}

nonisolated private struct CreateRecordBody: Encodable {
  let kind: AccountDataType
  let payload: AccountDataPayload
}

nonisolated private struct UpdateRecordBody: Encodable {
  let baseRevision: Int
  let payload: AccountDataPayload
}

nonisolated struct BankHubStatus: Decodable, Equatable, Sendable {
  enum Verification: String, Decodable, Sendable {
    case unverified
    case verified
  }

  enum Reason: String, Decodable, Sendable {
    case disabled
    case contractTermsCoverageUnverified = "contract_terms_coverage_unverified"
    case available
  }

  let enabled: Bool
  let provider: String
  let mode: String
  let verification: Verification
  let reason: Reason
}

nonisolated struct BankHubAPIClient: Sendable {
  let api: ServerAPIClient

  func status() async throws -> BankHubStatus {
    try await api.decode(
      BankHubStatus.self,
      method: "GET",
      path: "v1/me/bank-hub/status"
    )
  }
}
