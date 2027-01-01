import Foundation
import GRDB

nonisolated extension Notification.Name {
  /// Posted after the complete Server cache is invalidated.
  static let serverCacheDidInvalidateAll = Notification.Name(
    "dev.xirothedev.tallylane.serverCacheDidInvalidateAll")
}

/// Durable **Server cache** for account and transaction data.
///
/// Network remains required to refresh account data. Cached rows are only a last-known view and
/// are marked stale when a refresh fails; they are never used to claim offline operation.
nonisolated struct ServerCache {
  enum CacheError: Error, Equatable {
    case unavailable
  }

  private let database: DatabaseQueue

  init(in directory: URL) throws {
    let manager = FileManager.default
    let protection = FileProtectionType.completeUntilFirstUserAuthentication
    do {
      try manager.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: protection])
      let url = directory.appendingPathComponent("server-cache.sqlite")
      try Self.prepareDatabaseFile(at: url, using: manager)
      var configuration = Configuration()
      configuration.prepareDatabase { connection in
        try connection.execute(sql: "PRAGMA secure_delete = ON")
        try connection.execute(sql: "PRAGMA temp_store = MEMORY")
      }
      let database = try DatabaseQueue(path: url.path, configuration: configuration)
      try Self.migrate(database)
      self.database = database
    } catch {
      throw CacheError.unavailable
    }
  }

  static func forApp(testID: UUID? = nil) throws -> Self {
    let root = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let name =
      testID.map { "TallylaneServerCacheTest-\($0.uuidString)" } ?? "TallylaneServerCache"
    return try Self(in: root.appendingPathComponent(name, isDirectory: true))
  }

  func saveConnections(_ connections: [SepayConnection]) throws {
    try database.write { connection in
      try connection.execute(sql: "DELETE FROM sepay_connections")
      for item in connections {
        let payload = try ServerJSON.encode(item)
        try connection.execute(
          sql: "INSERT INTO sepay_connections (id, payload, created_at, stale) VALUES (?, ?, ?, 0)",
          arguments: [item.id.uuidString, payload, item.createdAt.timeIntervalSince1970])
      }
    }
  }

  func loadConnections() throws -> [SepayConnection] {
    try database.read { connection in
      let rows = try Data.fetchAll(
        connection,
        sql: "SELECT payload FROM sepay_connections ORDER BY created_at DESC, id ASC")
      return try rows.map { try ServerJSON.decode(SepayConnection.self, from: $0) }
    }
  }

  func replaceTransactions(
    _ items: [SepayTransaction], nextCursor: String?, updatedAt: Date = Date()
  ) throws {
    try database.write { connection in
      try connection.execute(sql: "DELETE FROM sepay_transactions")
      for (index, item) in items.enumerated() {
        let payload = try ServerJSON.encode(item)
        try connection.execute(
          sql: "INSERT INTO sepay_transactions (id, payload, ordinal, stale) VALUES (?, ?, ?, 0)",
          arguments: [item.id.uuidString, payload, index])
      }
      try Self.upsertSepayFeedState(connection, nextCursor: nextCursor, updatedAt: updatedAt)
    }
  }

  func appendTransactions(
    _ items: [SepayTransaction], nextCursor: String?, updatedAt: Date = Date()
  ) throws {
    try database.write { connection in
      let existing = Set(
        try String.fetchAll(connection, sql: "SELECT id FROM sepay_transactions"))
      var ordinal =
        try Int.fetchOne(
          connection,
          sql: "SELECT COALESCE(MAX(ordinal), -1) + 1 FROM sepay_transactions")
        ?? 0
      for item in items where !existing.contains(item.id.uuidString) {
        let payload = try ServerJSON.encode(item)
        try connection.execute(
          sql: "INSERT INTO sepay_transactions (id, payload, ordinal, stale) VALUES (?, ?, ?, 0)",
          arguments: [item.id.uuidString, payload, ordinal])
        ordinal += 1
      }
      try Self.upsertSepayFeedState(connection, nextCursor: nextCursor, updatedAt: updatedAt)
    }
  }

  func updateTransaction(_ item: SepayTransaction) throws {
    try database.write { connection in
      try connection.execute(
        sql: "UPDATE sepay_transactions SET payload = ? WHERE id = ?",
        arguments: [try ServerJSON.encode(item), item.id.uuidString])
    }
  }

  func loadTransactions() throws -> [SepayTransaction] {
    try database.read { connection in
      let rows = try Data.fetchAll(
        connection, sql: "SELECT payload FROM sepay_transactions ORDER BY ordinal ASC")
      return try rows.map { try ServerJSON.decode(SepayTransaction.self, from: $0) }
    }
  }

  func transactionFeedCursor() throws -> String? {
    try database.read { connection in
      try String.fetchOne(connection, sql: "SELECT next_cursor FROM sepay_feed_state WHERE id = 1")
    }
  }

  func transactionSyncDate() throws -> Date? {
    try database.read { connection in
      try Double.fetchOne(connection, sql: "SELECT updated_at FROM sepay_feed_state WHERE id = 1")
        .map(Date.init(timeIntervalSince1970:))
    }
  }

  func saveAccountChanges(
    _ changes: [AccountDataChange],
    cursor: String?,
    key: String = "all",
    updatedAt: Date = Date()
  ) throws {
    try database.write { connection in
      for change in changes {
        let record = change.record
        let payload = try ServerJSON.encode(record)
        let deleted = record.deletedAt == nil ? 0 : 1
        try connection.execute(
          sql: """
            INSERT INTO account_records (
              kind, id, payload, revision, deleted, updated_at, stale
            )
            VALUES (?, ?, ?, ?, ?, ?, 0)
            ON CONFLICT(kind, id) DO UPDATE SET
              payload = excluded.payload,
              revision = excluded.revision,
              deleted = excluded.deleted,
              updated_at = excluded.updated_at,
              stale = 0
            WHERE excluded.revision >= account_records.revision
            """,
          arguments: [
            record.kind.rawValue, record.id.uuidString, payload, record.revision, deleted,
            record.updatedAt.timeIntervalSince1970,
          ])
      }
      try connection.execute(sql: "UPDATE account_records SET stale = 0")
      if let cursor {
        try connection.execute(
          sql: """
            INSERT INTO account_feed_state (key, cursor, updated_at) VALUES (?, ?, ?)
            ON CONFLICT(key) DO UPDATE SET
              cursor = excluded.cursor,
              updated_at = excluded.updated_at
            """, arguments: [key, cursor, updatedAt.timeIntervalSince1970])
      }
    }
  }

  func loadAccountRecords(kind: AccountDataType? = nil) throws -> [AccountDataRecord] {
    try database.read { connection in
      let rows: [Data]
      if let kind {
        rows = try Data.fetchAll(
          connection,
          sql: """
            SELECT payload FROM account_records
            WHERE deleted = 0 AND kind = ?
            ORDER BY updated_at DESC, id ASC
            """, arguments: [kind.rawValue])
      } else {
        rows = try Data.fetchAll(
          connection,
          sql: """
            SELECT payload FROM account_records
            WHERE deleted = 0
            ORDER BY updated_at DESC, id ASC
            """)
      }
      return try rows.map { try ServerJSON.decode(AccountDataRecord.self, from: $0) }
    }
  }

  func accountFeedCursor(key: String = "all") throws -> String? {
    try database.read { connection in
      try String.fetchOne(
        connection, sql: "SELECT cursor FROM account_feed_state WHERE key = ?", arguments: [key])
    }
  }

  func accountSyncDate(key: String = "all") throws -> Date? {
    try database.read { connection in
      try Double.fetchOne(
        connection, sql: "SELECT updated_at FROM account_feed_state WHERE key = ?",
        arguments: [key]
      ).map(Date.init(timeIntervalSince1970:))
    }
  }

}

nonisolated extension ServerCache {
  func loadAccountTombstones() throws -> [AccountDataType: [UUID: Int]] {
    try database.read { connection in
      let rows = try Row.fetchAll(
        connection,
        sql: "SELECT kind, id, revision FROM account_records WHERE deleted = 1")
      var tombstones: [AccountDataType: [UUID: Int]] = [:]
      for row in rows {
        let kindRaw: String = row["kind"]
        let idRaw: String = row["id"]
        let revision: Int = row["revision"]
        guard let kind = AccountDataType(rawValue: kindRaw), let id = UUID(uuidString: idRaw) else {
          continue
        }
        tombstones[kind, default: [:]][id] = revision
      }
      return tombstones
    }
  }

  func markSePayStale() throws {
    try database.write { connection in
      try connection.execute(sql: "UPDATE sepay_connections SET stale = 1")
      try connection.execute(sql: "UPDATE sepay_transactions SET stale = 1")
    }
  }

  func markAccountRecordsStale() throws {
    try database.write { connection in
      try connection.execute(sql: "UPDATE account_records SET stale = 1 WHERE deleted = 0")
    }
  }

  func hasStaleRows() throws -> Bool {
    try database.read { connection in
      let count =
        try Int.fetchOne(
          connection,
          sql: """
            SELECT (SELECT COUNT(*) FROM sepay_connections WHERE stale = 1)
                 + (SELECT COUNT(*) FROM sepay_transactions WHERE stale = 1)
                 + (SELECT COUNT(*) FROM account_records WHERE deleted = 0 AND stale = 1)
            """) ?? 0
      return count > 0
    }
  }

  func hasStaleSepayRows() throws -> Bool {
    try database.read { connection in
      let count =
        try Int.fetchOne(
          connection,
          sql: """
            SELECT (SELECT COUNT(*) FROM sepay_connections WHERE stale = 1)
                 + (SELECT COUNT(*) FROM sepay_transactions WHERE stale = 1)
            """) ?? 0
      return count > 0
    }
  }

  func hasStaleAccountRows() throws -> Bool {
    try database.read { connection in
      let count =
        try Int.fetchOne(
          connection,
          sql: "SELECT COUNT(*) FROM account_records WHERE deleted = 0 AND stale = 1") ?? 0
      return count > 0
    }
  }

  /// Drops cached account data and resets the feed cursor so the next refresh replays from the
  /// server change log rather than treating stale local rows as authoritative.
  func invalidateAccountData(kind: AccountDataType? = nil) throws {
    try database.write { connection in
      if let kind {
        try connection.execute(
          sql: "DELETE FROM account_records WHERE kind = ?", arguments: [kind.rawValue])
      } else {
        try connection.execute(sql: "DELETE FROM account_records")
      }
      try connection.execute(sql: "DELETE FROM account_feed_state")
    }
  }

  /// Drops every cached server dataset and cursor so account, transaction, and connection data
  /// must be fetched again from the server.
  func invalidateAll() throws {
    try database.write { connection in
      try connection.execute(sql: "DELETE FROM sepay_connections")
      try connection.execute(sql: "DELETE FROM sepay_transactions")
      try connection.execute(sql: "DELETE FROM sepay_feed_state")
      try connection.execute(sql: "DELETE FROM account_records")
      try connection.execute(sql: "DELETE FROM account_feed_state")
    }
  }
  private static func upsertSepayFeedState(
    _ connection: Database,
    nextCursor: String?,
    updatedAt: Date
  ) throws {
    try connection.execute(
      sql: """
        INSERT INTO sepay_feed_state (id, next_cursor, updated_at) VALUES (1, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
          next_cursor = excluded.next_cursor,
          updated_at = excluded.updated_at
        """, arguments: [nextCursor, updatedAt.timeIntervalSince1970])
  }

  private static func prepareDatabaseFile(at url: URL, using manager: FileManager) throws {
    guard !manager.fileExists(atPath: url.path) else { return }
    do {
      try Data().write(
        to: url,
        options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
    } catch CocoaError.fileWriteFileExists {
      // Another scene initialized the shared database.
    }
  }

  private static let initialSchemaSQL = """
    CREATE TABLE sepay_connections (
      id TEXT PRIMARY KEY NOT NULL,
      payload BLOB NOT NULL,
      created_at REAL NOT NULL
    );
    CREATE TABLE sepay_transactions (
      id TEXT PRIMARY KEY NOT NULL,
      payload BLOB NOT NULL,
      ordinal INTEGER NOT NULL
    );
    CREATE TABLE sepay_feed_state (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      next_cursor TEXT,
      updated_at REAL NOT NULL
    );
    CREATE TABLE account_records (
      kind TEXT NOT NULL,
      id TEXT NOT NULL,
      payload BLOB NOT NULL,
      revision INTEGER NOT NULL,
      deleted INTEGER NOT NULL,
      updated_at REAL NOT NULL,
      PRIMARY KEY (kind, id)
    );
    CREATE TABLE account_feed_state (
      key TEXT PRIMARY KEY NOT NULL,
      cursor TEXT NOT NULL,
      updated_at REAL NOT NULL
    );
    """

  private static func migrate(_ database: DatabaseQueue) throws {
    var migrator = DatabaseMigrator()
    migrator.registerMigration("serverCache.v1") { connection in
      try connection.execute(sql: Self.initialSchemaSQL)
    }
    migrator.registerMigration("serverCache.v2") { connection in
      try connection.execute(
        sql: """
          ALTER TABLE sepay_connections ADD COLUMN stale INTEGER NOT NULL DEFAULT 0;
          ALTER TABLE sepay_transactions ADD COLUMN stale INTEGER NOT NULL DEFAULT 0;
          ALTER TABLE account_records ADD COLUMN stale INTEGER NOT NULL DEFAULT 0;
          """)
    }
    migrator.registerMigration("serverCache.v3") { connection in
      try connection.execute(
        sql: """
          UPDATE sepay_connections SET stale = 1;
          UPDATE sepay_transactions SET stale = 1;
          UPDATE account_records SET stale = 1;
          """)
    }
    try migrator.migrate(database)
  }
}
