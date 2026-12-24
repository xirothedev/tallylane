import Foundation
import GRDB

struct LedgerValue: Codable, Equatable {
  enum Direction: String, Codable { case inflow, outflow }
  enum Meaning: String, Codable { case expense, income, internalTransfer, refund, unknown }
  let minorUnits: Int64
  let currencyCode: String
  let direction: Direction
  let meaning: Meaning
  let amountConfirmed: Bool
  let directionConfirmed: Bool
  let meaningConfirmed: Bool
  let category: String?
  let categoryConfirmed: Bool
  let accountID: String?
  let accountConfirmed: Bool
  let sourceID: String?
  let sourceConfirmed: Bool
  let occurredAt: Date
}

struct LedgerCurrent {
  let value: LedgerValue
  let version: Int64
}

struct LedgerRevision {
  let before: LedgerValue
  let after: LedgerValue
  let origin: String
  let time: Date
}

/// A local-only repository.
///
/// Not wired to application user data.
final class LedgerRepository {
  enum RepositoryError: Error, Equatable {
    case missing, deleted, conflict, invalidAmount, invalidDate, incompatibleSchema, invalidReview,
      storageFailure, photoAlreadyCaptured
  }
  enum CitationStatus: Equatable {
    case current, staleRetained, staleUnavailable, deletedRetained, deletedUnavailable, missing
  }
  enum HistoryTarget {
    case active(expectedVersion: Int64)
    case deleted
  }
  let queue: DatabaseQueue

  convenience init(url: URL) throws {
    #if DEBUG
      try self.init(url: url, injectMigrationFailureAt: nil)
    #else
      // No protected production repository exists yet; reject before opening a file.
      throw RepositoryError.storageFailure
    #endif
  }

  #if DEBUG
    convenience init(syntheticMigrationFailureURL url: URL, atStep: Int = 1) throws {
      try self.init(url: url, injectMigrationFailureAt: atStep)
    }
  #endif

  private init(url: URL, injectMigrationFailureAt: Int?) throws {
    queue = try DatabaseQueue(path: url.path)
    try queue.write { connection in
      let version = try Int.fetchOne(connection, sql: "PRAGMA user_version") ?? 0
      try Self.validateOpenVersion(version)
      if version == 0 {
        try Self.createInitialSchema(connection)
      }
      #if DEBUG
        try Self.migrateSyntheticSchema(
          connection, version: version, injectMigrationFailureAt: injectMigrationFailureAt)
      #endif
    }
  }

  func create(id: UUID, value: LedgerValue) throws {
    let data = try encode(value)
    let key = id.uuidString
    try queue.write { connection in
      if try String.fetchOne(
        connection, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
        != nil
      {
        throw RepositoryError.deleted
      }
      try connection.execute(
        sql: "INSERT INTO records (id, version, value) VALUES (?, 1, ?)", arguments: [key, data])
    }
  }

  func update(id: UUID, expectedVersion: Int64, value: LedgerValue, origin: String, at time: Date)
    throws
  {
    let data = try encode(value)
    guard !origin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      time.timeIntervalSince1970.isFinite
    else { throw RepositoryError.invalidReview }
    let key = id.uuidString
    try queue.write { connection in
      guard
        let row = try Row.fetchOne(
          connection, sql: "SELECT version, value FROM records WHERE id = ?", arguments: [key])
      else {
        throw RepositoryError.missing
      }
      let old: Data = row["value"]
      let version: Int64 = row["version"]
      guard version == expectedVersion else { throw RepositoryError.conflict }
      let (next, overflow) = version.addingReportingOverflow(1)
      guard !overflow else { throw Spending.CalculationError.overflow }
      try connection.execute(
        sql: "UPDATE records SET value = ?, version = ? WHERE id = ?", arguments: [data, next, key])
      try connection.execute(
        sql: "INSERT INTO revisions VALUES (?, ?, ?, ?, ?, ?)",
        arguments: [key, next, old, data, origin, time.timeIntervalSince1970])
    }
  }

  func current(id: UUID) throws -> LedgerCurrent? {
    let row = try queue.read { connection in
      try Row.fetchOne(
        connection, sql: "SELECT version, value FROM records WHERE id = ?",
        arguments: [id.uuidString])
    }
    guard let row else { return nil }
    let data: Data = row["value"]
    let version: Int64 = row["version"]
    return LedgerCurrent(value: try decode(data), version: version)
  }

  func history(id: UUID) throws -> [LedgerRevision] {
    let rows = try queue.read { connection in
      try Row.fetchAll(
        connection,
        sql:
          "SELECT before_value, after_value, origin, time FROM revisions WHERE id = ? ORDER BY "
          + "version",
        arguments: [id.uuidString])
    }
    return try rows.map { row in
      let before: Data = row["before_value"]
      let after: Data = row["after_value"]
      let time: Double = row["time"]
      return LedgerRevision(
        before: try decode(before), after: try decode(after), origin: row["origin"],
        time: Date(timeIntervalSince1970: time))
    }
  }

  func delete(id: UUID, expectedVersion: Int64, removeHistory: Bool) throws {
    let key = id.uuidString
    try queue.write { connection in
      guard
        let currentVersion = try Int64.fetchOne(
          connection, sql: "SELECT version FROM records WHERE id = ?", arguments: [key])
      else { throw RepositoryError.missing }
      guard currentVersion == expectedVersion else { throw RepositoryError.conflict }
      #if DEBUG
        // The pending input is independent; deleting one candidate only unlinks that candidate.
        try connection.execute(
          sql: "DELETE FROM pending_candidates WHERE transaction_id = ?", arguments: [key])
      #endif
      try connection.execute(sql: "INSERT INTO tombstones (id) VALUES (?)", arguments: [key])
      try connection.execute(sql: "DELETE FROM records WHERE id = ?", arguments: [key])
      if removeHistory {
        try connection.execute(sql: "DELETE FROM revisions WHERE id = ?", arguments: [key])
        #if DEBUG
          try connection.execute(sql: "DELETE FROM editor_entries WHERE id = ?", arguments: [key])
          try connection.execute(
            sql: "DELETE FROM owned_observations WHERE owner_id = ?", arguments: [key])
          try connection.execute(
            sql: "DELETE FROM match_links WHERE owner_id = ? OR candidate_id = ?",
            arguments: [key, key])
        #endif
      }
    }
  }

  func eraseHistory(id: UUID, target: HistoryTarget) throws {
    let key = id.uuidString
    try queue.write { connection in
      let current = try Int64.fetchOne(
        connection, sql: "SELECT version FROM records WHERE id = ?", arguments: [key])
      let deleted =
        try String.fetchOne(
          connection, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
        != nil
      guard current != nil || deleted else { throw RepositoryError.missing }
      switch target {
      case .active(let expected):
        guard current == expected else { throw RepositoryError.conflict }
      case .deleted:
        guard deleted && current == nil else { throw RepositoryError.conflict }
        #if DEBUG
          try connection.execute(
            sql: "DELETE FROM owned_observations WHERE owner_id = ?", arguments: [key])
          try connection.execute(
            sql: "DELETE FROM match_links WHERE owner_id = ? OR candidate_id = ?",
            arguments: [key, key])
        #endif
      }
      try connection.execute(sql: "DELETE FROM revisions WHERE id = ?", arguments: [key])
      #if DEBUG
        try connection.execute(
          sql: "DELETE FROM editor_entries WHERE id = ? AND version != ?",
          arguments: [key, current ?? -1])
      #endif
    }
  }

  func citationStatus(id: UUID, version: Int64) throws -> CitationStatus {
    let key = id.uuidString
    return try queue.read { connection in
      guard version > 0 else { return .missing }
      if let current = try Int64.fetchOne(
        connection, sql: "SELECT version FROM records WHERE id = ?", arguments: [key])
      {
        guard version <= current else { return .missing }
        if version == current { return .current }
        let retained = try Int64.fetchOne(
          connection, sql: "SELECT version FROM revisions WHERE id = ? AND version = ?",
          arguments: [key, version + 1])
        return retained == nil ? .staleUnavailable : .staleRetained
      }
      guard
        try String.fetchOne(
          connection, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
          != nil
      else { return .missing }
      let next = version == Int64.max ? version : version + 1
      let snapshot = try Int64.fetchOne(
        connection,
        sql: "SELECT version FROM revisions WHERE id = ? AND (version = ? OR version = ?) LIMIT 1",
        arguments: [key, version, next])
      return snapshot == nil ? .deletedUnavailable : .deletedRetained
    }
  }

  func totals() throws -> [String: Int64] {
    let values = try queue.read { connection in
      try Data.fetchAll(connection, sql: "SELECT value FROM records")
    }
    let entries = try values.map { data in
      let value = try decode(data)
      return Spending.Entry(
        amount: try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode),
        direction: value.direction == .outflow ? .outflow : .inflow,
        meaning: spendingMeaning(value.meaning), amountConfirmed: value.amountConfirmed,
        directionConfirmed: value.directionConfirmed, meaningConfirmed: value.meaningConfirmed,
        category: value.category)
    }
    return try Spending.total(entries)
  }

  func encode(_ value: LedgerValue) throws -> Data {
    _ = try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode)
    guard value.minorUnits >= 0 else { throw RepositoryError.invalidAmount }
    guard value.occurredAt.timeIntervalSince1970.isFinite else { throw RepositoryError.invalidDate }
    return try JSONEncoder().encode(value)
  }

  func decode(_ data: Data) throws -> LedgerValue {
    let value = try JSONDecoder().decode(LedgerValue.self, from: data)
    _ = try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode)
    guard value.minorUnits >= 0 else { throw RepositoryError.invalidAmount }
    guard value.occurredAt.timeIntervalSince1970.isFinite else { throw RepositoryError.invalidDate }
    return value
  }

  func spendingMeaning(_ meaning: LedgerValue.Meaning) -> Spending.Meaning {
    switch meaning {
    case .expense: .expense
    case .income: .income
    case .internalTransfer: .internalTransfer
    case .refund: .refund
    case .unknown: .unknown
    }
  }
}

extension LedgerRepository {
  /// Creates the version-1 ledger tables on an empty database.
  static func createInitialSchema(_ connection: Database) throws {
    // Never adopt an unrelated SQLite database as a new ledger.
    let existing =
      try Int.fetchOne(
        connection,
        sql:
          "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'"
      ) ?? 0
    guard existing == 0 else { throw RepositoryError.incompatibleSchema }
    try connection.execute(
      sql: """
        CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB
          NOT NULL);
        CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB
          NOT NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0),
          time REAL NOT NULL, PRIMARY KEY(id, version));
        CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL);
        PRAGMA user_version = 1;
        """)
  }

  static func validateOpenVersion(_ version: Int) throws {
    #if DEBUG
      guard (0...4).contains(version) else {
        throw RepositoryError.incompatibleSchema
      }
    #else
      guard version == 0 || version == 1 else { throw RepositoryError.incompatibleSchema }
    #endif
  }
}
