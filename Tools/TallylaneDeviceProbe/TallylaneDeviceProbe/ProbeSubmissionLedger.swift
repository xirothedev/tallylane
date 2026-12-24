#if DEBUG
  import Foundation
  import GRDB

  /// One-shot experiment for an exclusively owned synthetic database.
  ///
  /// It does not inspect or submit system requests and offers no reset or deletion.
  nonisolated final class ProbeSubmissionLedger: @unchecked Sendable {
    enum LedgerError: Error { case unavailable }
    private static let schema =
      "CREATE TABLE synthetic_submission_claim (slot INTEGER PRIMARY KEY CHECK (slot = 1), "
      + "claim_id TEXT NOT NULL UNIQUE)"
    private let queue: DatabaseQueue

    init(queue: DatabaseQueue, create: Bool) throws {
      self.queue = queue
      do {
        if create {
          try queue.write { connection in
            guard try Int.fetchOne(connection, sql: "PRAGMA user_version") == 0,
              try Self.objects(connection).isEmpty
            else { throw LedgerError.unavailable }
            try connection.execute(sql: Self.schema)
            try connection.execute(sql: "PRAGMA user_version = 1")
          }
        } else {
          try queue.read { connection in
            let objects = try Self.objects(connection)
            guard try Int.fetchOne(connection, sql: "PRAGMA user_version") == 1, objects.count == 1
            else {
              throw LedgerError.unavailable
            }
            let kind: String = objects[0]["type"]
            let name: String = objects[0]["name"]
            let sql: String? = objects[0]["sql"]
            guard kind == "table", name == "synthetic_submission_claim", sql == Self.schema else {
              throw LedgerError.unavailable
            }
          }
        }
      } catch { throw LedgerError.unavailable }
    }

    private static func objects(_ connection: Database) throws -> [Row] {
      try Row.fetchAll(
        connection,
        sql:
          "SELECT type, name, sql FROM sqlite_master WHERE substr(name, 1, 7) <> 'sqlite_' "
          + "ORDER BY name"
      )
    }

    /// Only the first caller may claim; a crash or unknown result never reopens the gate.
    ///
    /// A successful claim does not indicate submission or invocation.
    func claim(_ id: UUID) throws -> Bool {
      do {
        return try queue.write { connection in
          guard
            try String.fetchOne(
              connection, sql: "SELECT claim_id FROM synthetic_submission_claim WHERE slot = 1")
              == nil
          else { return false }
          try connection.execute(
            sql: "INSERT INTO synthetic_submission_claim (slot, claim_id) VALUES (1, ?)",
            arguments: [id.uuidString])
          return true
        }
      } catch { throw LedgerError.unavailable }
    }

    func claimedID() throws -> UUID? {
      do {
        return try queue.read { connection in
          guard
            let text = try String.fetchOne(
              connection, sql: "SELECT claim_id FROM synthetic_submission_claim WHERE slot = 1")
          else { return nil }
          guard let id = UUID(uuidString: text), id.uuidString == text else {
            throw LedgerError.unavailable
          }
          return id
        }
      } catch { throw LedgerError.unavailable }
    }
  }
#endif
