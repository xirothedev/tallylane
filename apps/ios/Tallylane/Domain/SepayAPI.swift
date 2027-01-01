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

/// What the owner says a transaction was.
///
/// Direction alone never establishes it.
nonisolated enum SepayDecision: String, Codable, CaseIterable, Sendable {
  case expense
  case income
  case internalTransfer = "internal_transfer"
  case refund
  case duplicate

  var titleKey: String { "review.decision." + rawValue }
}

nonisolated struct SepayReview: Codable, Equatable, Sendable {
  let decision: SepayDecision?
  let revision: Int
  let reviewedAt: Date
}

/// A SePay time, kept as sent and parsed once.
///
/// SePay omits the zone and reports Vietnam local time.
nonisolated struct SepayTimestamp: Codable, Equatable, Sendable {
  let raw: String
  /// Nil when the text is not a time this app can read.
  let date: Date?

  init(_ raw: String) {
    self.raw = raw
    var text = raw.trimmingCharacters(in: .whitespaces)
    if let gap = text.firstIndex(of: " ") { text.replaceSubrange(gap...gap, with: "T") }
    if let dot = text.firstIndex(of: ".") {
      let end = text[text.index(after: dot)...].firstIndex { !$0.isNumber } ?? text.endIndex
      text.removeSubrange(dot..<end)
    }
    let hasZone = text.dropFirst("yyyy-MM-dd".count).contains { "Zz+-".contains($0) }
    date = ServerJSON.parseDate(hasZone ? text : text + "+07:00")
  }

  init(from decoder: any Decoder) throws {
    self.init(try decoder.singleValueContainer().decode(String.self))
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(raw)
  }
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
  let occurredAt: SepayTimestamp?
  let possibleDuplicate: Bool
  let possibleDuplicateOfId: UUID?
  let receivedAt: Date
  var review: SepayReview?

  var decision: SepayDecision? { review?.decision }

  /// Mirrors the server's rule, so the app only offers choices the server accepts.
  var allowedDecisions: [SepayDecision] {
    var allowed: [SepayDecision] = []
    if let amount = amountMinorUnitsValue, amount > 0 {
      switch direction {
      case .outgoing: allowed = [.expense, .internalTransfer]
      case .incoming: allowed = [.income, .internalTransfer, .refund]
      case nil: break
      }
    }
    if possibleDuplicate { allowed.append(.duplicate) }
    return allowed
  }

  var needsReview: Bool { decision == nil && !allowedDecisions.isEmpty }

  /// Money that may have been spent but cannot be reviewed, because its amount or direction is
  /// missing.
  var hasUnreadableSpending: Bool {
    guard decision == nil, !needsReview, direction != .incoming else { return false }
    return amountMinorUnitsValue == nil || (direction == nil && amountMinorUnitsValue != 0)
  }

  var sourceLabel: String {
    provider == "sepay" ? "SePay" : provider
  }

  var amountMinorUnitsValue: Int64? {
    amountMinorUnits.flatMap(Int64.init)
  }

  /// When the transaction happened, or when the server received it if that is unknown.
  var occurredDate: Date { occurredAt?.date ?? receivedAt }

  var displayTitle: String {
    let raw = content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !raw.isEmpty { return raw }
    let detail = description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !detail.isEmpty { return detail }
    return providerTransactionId
  }

  func matches(_ needle: String) -> Bool {
    [content, description, providerTransactionId, referenceCode, bankCode, accountNumber]
      .compactMap(\.self)
      .contains { $0.localizedStandardContains(needle) }
  }

  func displayAmount(locale: Locale) -> String {
    let currency = currency ?? "VND"
    guard let minorUnits = amountMinorUnitsValue else {
      return amountMinorUnits.map { "\($0) \(currency)" } ?? "\(currency)"
    }
    return MinorUnitText.signed(
      minorUnits: minorUnits, inflow: direction.map { $0 == .incoming }, currencyCode: currency,
      locale: locale)
  }

  /// The date for a list row, which leaves out the year while it is the current one.
  func rowDate(locale: Locale, now: Date = Date()) -> String {
    let zone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    guard calendar.isDate(occurredDate, equalTo: now, toGranularity: .year) else {
      return displayDate(locale: locale)
    }
    var style = Date.FormatStyle.dateTime.day().month(.abbreviated).hour().minute().locale(locale)
    style.timeZone = zone
    return occurredDate.formatted(style)
  }

  func displayDate(locale: Locale) -> String {
    var style = Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)
    style.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
    return occurredDate.formatted(style)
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

  func review(id: UUID, decision: SepayDecision?, baseRevision: Int) async throws
    -> SepayTransaction
  {
    try await api.decode(
      SepayTransaction.self,
      method: "PUT",
      path: "v1/me/transactions/\(id.uuidString.lowercased())/review",
      body: try ServerJSON.encode(ReviewBody(decision: decision, baseRevision: baseRevision))
    )
  }

  func transactions(cursor: String? = nil, limit: Int = 100) async throws -> SepayFeedPage {
    try await api.decode(
      SepayFeedPage.self,
      method: "GET",
      path: "v1/me/transactions",
      queryItems: ServerQuery.paginated(cursor: cursor, limit: limit)
    )
  }
}

nonisolated private struct CreateConnectionBody: Encodable {
  let label: String?
}

nonisolated private struct EmptyBody: Encodable {}

nonisolated private struct ReviewBody: Encodable {
  let decision: SepayDecision?
  let baseRevision: Int

  enum CodingKeys: CodingKey { case decision, baseRevision }

  /// The server requires `decision`, so withdrawing one sends an explicit null.
  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(decision, forKey: .decision)
    try container.encode(baseRevision, forKey: .baseRevision)
  }
}

nonisolated private func normalizedLabel(_ label: String?) -> String? {
  guard
    let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines),
    !trimmed.isEmpty
  else {
    return nil
  }
  return trimmed
}
