import Foundation

/// Where typed transactions and their drafts are kept.
///
/// Every write names the revision it replaces.
protocol ManualEntryPersistence {
  func load() async throws -> ManualEntry.Snapshot
  /// `record.serverRevision` is the revision being replaced, 0 for a new draft.
  func saveDraft(_ record: ManualEntry.DraftRecord) async throws
  /// `record.version` is the revision this write creates.
  func saveRecord(_ record: ManualEntry.Record, completing: ManualEntry.DraftRecord?) async throws
  func delete(id: UUID, revision: Int) async throws
}

/// The authenticated account's manual transactions on the Tallylane server.
struct ServerManualEntries: ManualEntryPersistence {
  let api: ServerAPIClient

  func load() async throws -> ManualEntry.Snapshot {
    var snapshot = ManualEntry.Snapshot()
    for item in try await items() {
      // An entry this build cannot read stays on the server untouched.
      if item.entry.status == .draft {
        guard let draft = item.entry.draft else { continue }
        snapshot.drafts.append(
          ManualEntry.DraftRecord(id: item.id, draft: draft, serverRevision: item.revision))
      } else if let record = record(from: item) {
        snapshot.records.append(record)
      }
    }
    return snapshot
  }

  /// Every page, oldest first.
  ///
  /// The server pages by id, which says nothing about age.
  private func items() async throws -> [ManualTransactionItem] {
    var items: [ManualTransactionItem] = []
    var cursor: String?
    repeat {
      let page = try await api.decode(
        ManualTransactionList.self, method: "GET", path: "v1/me/manual-transactions",
        queryItems: cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? [])
      items += page.items
      // A cursor that does not move would never end.
      if let next = page.next, next == cursor { throw ServerAPIError.invalidResponse }
      cursor = page.next
    } while cursor != nil
    return items.sorted {
      ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString)
    }
  }

  func saveDraft(_ record: ManualEntry.DraftRecord) async throws {
    let entry = ManualTransactionEntry(record.draft, status: .draft)
    try await put(record.id, baseRevision: record.serverRevision, entry: entry)
  }

  func saveRecord(_ record: ManualEntry.Record, completing: ManualEntry.DraftRecord?) async throws {
    var entry = ManualTransactionEntry(record.draft, status: .recorded)
    entry.possibleDuplicateOf = record.possibleDuplicateOf
    try await put(
      record.id, baseRevision: Int(record.version) - 1, entry: entry, completing: completing)
  }

  func delete(id: UUID, revision: Int) async throws {
    _ = try await api.perform(
      method: "DELETE", path: path(id), headers: ["X-Base-Revision": String(revision)])
  }

  private func put(
    _ id: UUID, baseRevision: Int, entry: ManualTransactionEntry,
    completing: ManualEntry.DraftRecord? = nil
  ) async throws {
    let write = ManualTransactionWrite(
      baseRevision: baseRevision, entry: entry,
      completingDraft: completing.map { .init(id: $0.id, revision: $0.serverRevision) })
    _ = try await api.perform(method: "PUT", path: path(id), body: ServerJSON.encode(write))
  }

  private func path(_ id: UUID) -> String {
    "v1/me/manual-transactions/\(id.uuidString.lowercased())"
  }

  private func record(from item: ManualTransactionItem) -> ManualEntry.Record? {
    guard let draft = item.entry.draft, let value = try? draft.ledgerValue(),
      let reviewed = try? draft.reviewed()
    else { return nil }
    let history = item.history
    let revisions = history.indices.compactMap { index -> ManualEntry.Revision? in
      let next = index + 1 < history.count ? history[index + 1].entry : item.entry
      guard let before = history[index].entry.draft, let after = next.draft,
        let beforeValue = try? before.ledgerValue(), let afterValue = try? after.ledgerValue()
      else { return nil }
      return ManualEntry.Revision(
        before: beforeValue, after: afterValue, beforeDraft: before, afterDraft: after,
        origin: "manual", time: history[index].replacedAt)
    }
    return ManualEntry.Record(
      id: item.id, draft: draft, reviewed: reviewed, value: value, version: Int64(item.revision),
      revisions: revisions, possibleDuplicateOf: item.entry.possibleDuplicateOf)
  }
}

nonisolated struct ManualTransactionEntry: Codable, Equatable, Sendable {
  enum Status: String, Codable, Sendable { case draft, recorded }

  var status: Status
  var amountText: String
  var amountConvention: String
  var currency: String
  var amountMinorUnits: String?
  var direction: String
  var meaning: String
  var amountConfirmed: Bool
  var directionConfirmed: Bool
  var meaningConfirmed: Bool
  var categoryConfirmed: Bool
  var category: String
  var note: String
  var account: String
  var source: String
  var occurredAt: Date
  var timeZone: String
  var photoFingerprints: [String]
  var possibleDuplicateOf: [UUID]

  // The server requires the key even when there is no amount yet.
  func encode(to encoder: any Encoder) throws {
    var values = encoder.container(keyedBy: CodingKeys.self)
    try values.encode(status, forKey: .status)
    try values.encode(amountText, forKey: .amountText)
    try values.encode(amountConvention, forKey: .amountConvention)
    try values.encode(currency, forKey: .currency)
    try values.encode(amountMinorUnits, forKey: .amountMinorUnits)
    try values.encode(direction, forKey: .direction)
    try values.encode(meaning, forKey: .meaning)
    try values.encode(amountConfirmed, forKey: .amountConfirmed)
    try values.encode(directionConfirmed, forKey: .directionConfirmed)
    try values.encode(meaningConfirmed, forKey: .meaningConfirmed)
    try values.encode(categoryConfirmed, forKey: .categoryConfirmed)
    try values.encode(category, forKey: .category)
    try values.encode(note, forKey: .note)
    try values.encode(account, forKey: .account)
    try values.encode(source, forKey: .source)
    try values.encode(occurredAt, forKey: .occurredAt)
    try values.encode(timeZone, forKey: .timeZone)
    try values.encode(photoFingerprints, forKey: .photoFingerprints)
    try values.encode(possibleDuplicateOf, forKey: .possibleDuplicateOf)
  }
}

extension ManualTransactionEntry {
  init(_ draft: ManualEntry.Draft, status: Status) {
    var minorUnits: String?
    if case .suggested(let amount) = (try? draft.parsed())?.amount {
      minorUnits = String(amount.minorUnits)
    }
    self.init(
      status: status, amountText: draft.amountText, amountConvention: draft.convention.rawValue,
      currency: draft.currency, amountMinorUnits: minorUnits,
      direction: draft.direction.rawValue, meaning: draft.meaning.rawValue,
      amountConfirmed: draft.amountConfirmed, directionConfirmed: draft.directionConfirmed,
      meaningConfirmed: draft.meaningConfirmed, categoryConfirmed: draft.categoryConfirmed,
      category: draft.category, note: draft.note, account: draft.account, source: draft.source,
      occurredAt: draft.date, timeZone: draft.timeZoneID,
      photoFingerprints: draft.photoFingerprints ?? [], possibleDuplicateOf: [])
  }

  var draft: ManualEntry.Draft? {
    guard let convention = ManualEntry.Convention(rawValue: amountConvention),
      let direction = ManualEntry.Direction(rawValue: direction),
      let meaning = ManualEntry.Meaning(rawValue: meaning)
    else { return nil }
    var draft = ManualEntry.Draft()
    draft.amountText = amountText
    draft.convention = convention
    draft.currency = currency
    draft.direction = direction
    draft.meaning = meaning
    draft.amountConfirmed = amountConfirmed
    draft.directionConfirmed = directionConfirmed
    draft.meaningConfirmed = meaningConfirmed
    draft.categoryConfirmed = categoryConfirmed
    draft.category = category
    draft.note = note
    draft.account = account
    draft.source = source
    draft.date = occurredAt
    draft.timeZoneID = timeZone
    draft.photoFingerprints = photoFingerprints.isEmpty ? nil : photoFingerprints
    return draft
  }
}

nonisolated struct ManualTransactionItem: Decodable, Sendable {
  struct Earlier: Decodable, Sendable {
    let replacedAt: Date
    let entry: ManualTransactionEntry
  }

  let id: UUID
  let revision: Int
  let createdAt: Date
  let entry: ManualTransactionEntry
  let history: [Earlier]
}

nonisolated struct ManualTransactionList: Decodable, Sendable {
  let items: [ManualTransactionItem]
  /// The cursor of the following page; absent or null on the last one.
  let next: String?
}

nonisolated struct ManualTransactionWrite: Encodable, Sendable {
  struct CompletingDraft: Encodable, Sendable {
    let id: UUID
    let revision: Int
  }

  let baseRevision: Int
  let entry: ManualTransactionEntry
  let completingDraft: CompletingDraft?
}
