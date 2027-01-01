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
  var next: String?
}

nonisolated struct AccountDataChange: Decodable, Equatable, Sendable {
  let seq: String
  let record: AccountDataRecord
}

nonisolated struct AccountDataFeed: Decodable, Equatable, Sendable {
  let changes: [AccountDataChange]
  let next: String?
  /// Absent from servers that only ever ended a feed with a short page.
  var hasMore: Bool?
}

/// Authenticated client for Server account data (Work/Inbox/Chat/Automation/Memory/Artifact).
nonisolated struct AccountDataAPIClient: Sendable {
  let api: ServerAPIClient

  /// Every record, read page by page, most recently updated first.
  func list(kind: AccountDataType? = nil) async throws -> [AccountDataRecord] {
    let base = kind.map { [URLQueryItem(name: "kind", value: $0.rawValue)] } ?? []
    var records: [AccountDataRecord] = []
    var cursor: String?
    repeat {
      let response = try await api.decode(
        AccountDataRecordList.self,
        method: "GET",
        path: "v1/me/account-data",
        queryItems: base + (cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
      )
      records += response.records
      // A cursor that does not move would never end.
      if let next = response.next, next == cursor { throw ServerAPIError.invalidResponse }
      cursor = response.next
    } while cursor != nil
    return records.sorted {
      ($0.updatedAt, $1.id.uuidString) > ($1.updatedAt, $0.id.uuidString)
    }
  }

  func feed(
    cursor: String? = nil,
    kind: AccountDataType? = nil,
    limit: Int = 100
  ) async throws -> AccountDataFeed {
    var query = ServerQuery.paginated(cursor: cursor, limit: limit)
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
