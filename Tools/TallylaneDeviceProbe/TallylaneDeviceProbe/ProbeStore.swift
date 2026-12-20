#if DEBUG
  import Foundation
  import GRDB

  /// An unconnected synthetic experiment.
  ///
  /// The caller owns and isolates the database; this type does not configure file protection or
  /// sidecars. Contention can fail with `unavailable`; retry must be an explicit caller decision.
  /// Do not hold the completion gate while waiting on a database.
  nonisolated final class ProbeStore: @unchecked Sendable {
    enum StoreError: Error { case unavailable }
    enum WriteResult: Equatable, Sendable {
      case inserted
      case existing(Int64)
    }
    struct Invocation: Equatable, Sendable {
      let attempt: UUID
      let occurrence: UUID
      let timestamp: Int64
    }
    struct Observation: Equatable, Sendable {
      let invocation: Invocation
      let result: Int64?
    }
    struct Snapshot: Equatable, Sendable {
      let staged: UUID?
      let observations: [Observation]
    }

    private static let resultsSchema =
      "CREATE TABLE diagnostic_results (occurrence TEXT PRIMARY KEY NOT NULL, marker INTEGER "
      + "NOT NULL)"
    private static let intentSchema =
      "CREATE TABLE diagnostic_intent (slot INTEGER PRIMARY KEY CHECK (slot = 1), occurrence "
      + "TEXT NOT NULL UNIQUE)"
    private static let invocationSchema =
      "CREATE TABLE diagnostic_invocations (attempt TEXT PRIMARY KEY NOT NULL, occurrence TEXT "
      + "NOT NULL, timestamp INTEGER NOT NULL)"
    private let queue: DatabaseQueue

    init(queue: DatabaseQueue, create: Bool) throws {
      self.queue = queue
      do {
        if create {
          try queue.write { connection in
            let version = try Int.fetchOne(connection, sql: "PRAGMA user_version")
            let objects = try Self.schemaObjects(connection)
            guard version == 0, objects.isEmpty else { throw StoreError.unavailable }
            try connection.execute(sql: Self.resultsSchema)
            try connection.execute(sql: Self.intentSchema)
            try connection.execute(sql: Self.invocationSchema)
            try connection.execute(sql: "PRAGMA user_version = 3")
          }
        } else {
          try queue.read { connection in
            let version = try Int.fetchOne(connection, sql: "PRAGMA user_version")
            let objects = try Self.schemaObjects(connection)
            guard version == 3, objects.count == 3 else { throw StoreError.unavailable }
            for (row, (name, schema)) in zip(
              objects,
              zip(
                ["diagnostic_intent", "diagnostic_invocations", "diagnostic_results"],
                [Self.intentSchema, Self.invocationSchema, Self.resultsSchema]))
            {
              let kind: String = row["type"]
              let actualName: String = row["name"]
              let definition: String? = row["sql"]
              guard kind == "table", actualName == name, definition == schema else {
                throw StoreError.unavailable
              }
            }
          }
        }
      } catch {
        throw StoreError.unavailable
      }
    }

    private static func schemaObjects(_ connection: Database) throws -> [Row] {
      try Row.fetchAll(
        connection,
        sql:
          "SELECT type, name, sql FROM sqlite_master WHERE substr(name, 1, 7) <> 'sqlite_' "
          + "ORDER BY name"
      )
    }

    /// Stage at most one synthetic occurrence; never replace another intent or reuse an occurrence
    /// for which a result is already present.
    func stage(_ occurrence: UUID) throws -> Bool {
      do {
        return try queue.write { connection in
          let key = occurrence.uuidString
          guard
            try String.fetchOne(
              connection, sql: "SELECT occurrence FROM diagnostic_intent WHERE slot = 1")
              == nil,
            try Int64.fetchOne(
              connection, sql: "SELECT marker FROM diagnostic_results WHERE occurrence = ?",
              arguments: [key]) == nil
          else { return false }
          try connection.execute(
            sql: "INSERT INTO diagnostic_intent (slot, occurrence) VALUES (1, ?)", arguments: [key])
          return true
        }
      } catch { throw StoreError.unavailable }
    }

    func staged() throws -> UUID? {
      do {
        return try queue.read { connection in
          guard
            let key = try String.fetchOne(
              connection, sql: "SELECT occurrence FROM diagnostic_intent WHERE slot = 1")
          else { return nil }
          guard let id = UUID(uuidString: key) else { throw StoreError.unavailable }
          return id
        }
      } catch { throw StoreError.unavailable }
    }

    func result(for occurrence: UUID) throws -> Int64? {
      do {
        return try queue.read { connection in
          try Int64.fetchOne(
            connection, sql: "SELECT marker FROM diagnostic_results WHERE occurrence = ?",
            arguments: [occurrence.uuidString])
        }
      } catch { throw StoreError.unavailable }
    }

    /// A point-in-time observation only, never authority to submit or delete.
    ///
    /// The hook exists only to exercise overlapping writes with synthetic data.
    func snapshot(afterReadingIntent: @Sendable () throws -> Void = {}) throws -> Snapshot {
      do {
        return try queue.read { connection in
          let stagedKey = try String.fetchOne(
            connection, sql: "SELECT occurrence FROM diagnostic_intent WHERE slot = 1")
          let staged: UUID?
          if let stagedKey {
            guard let id = UUID(uuidString: stagedKey) else { throw StoreError.unavailable }
            staged = id
          } else {
            staged = nil
          }
          try afterReadingIntent()
          let rows = try Row.fetchAll(
            connection,
            sql: """
              SELECT i.attempt, i.occurrence, i.timestamp, r.marker
              FROM diagnostic_invocations i
              LEFT JOIN diagnostic_results r ON r.occurrence = i.occurrence
              ORDER BY i.timestamp DESC, i.attempt ASC LIMIT 20
              """)
          let observations = try rows.map { row in
            let attempt: String? = row["attempt"]
            let occurrence: String? = row["occurrence"]
            let timestamp: Int64? = row["timestamp"]
            let marker: Int64? = row["marker"]
            guard let attempt, let attemptID = UUID(uuidString: attempt),
              let occurrence, let occurrenceID = UUID(uuidString: occurrence), let timestamp
            else { throw StoreError.unavailable }
            return Observation(
              invocation: Invocation(
                attempt: attemptID, occurrence: occurrenceID, timestamp: timestamp),
              result: marker)
          }
          return Snapshot(staged: staged, observations: observations)
        }
      } catch { throw StoreError.unavailable }
    }

    /// Records only synthetic identifiers and a caller-provided timestamp.
    ///
    /// The same attempt can be recorded again only with identical contents.
    func recordInvocation(_ invocation: Invocation) throws -> Bool {
      do {
        return try queue.write { connection in
          let attempt = invocation.attempt.uuidString
          let occurrence = invocation.occurrence.uuidString
          if let row = try Row.fetchOne(
            connection,
            sql: "SELECT occurrence, timestamp FROM diagnostic_invocations WHERE attempt = ?",
            arguments: [attempt])
          {
            let storedOccurrence: String? = row["occurrence"]
            let storedTimestamp: Int64? = row["timestamp"]
            guard storedOccurrence == occurrence, storedTimestamp == invocation.timestamp else {
              throw StoreError.unavailable
            }
            return false
          }
          let staged = try String.fetchOne(
            connection, sql: "SELECT occurrence FROM diagnostic_intent WHERE slot = 1")
          let result = try Int64.fetchOne(
            connection, sql: "SELECT marker FROM diagnostic_results WHERE occurrence = ?",
            arguments: [occurrence])
          guard staged == occurrence || result != nil else { throw StoreError.unavailable }
          try connection.execute(
            sql:
              "INSERT INTO diagnostic_invocations (attempt, occurrence, timestamp) VALUES (?, "
              + "?, ?)",
            arguments: [attempt, occurrence, invocation.timestamp])
          return true
        }
      } catch { throw StoreError.unavailable }
    }

    /// Returns at most the newest 100 synthetic observations in stable order.
    func invocations() throws -> [Invocation] {
      do {
        return try queue.read { connection in
          let rows = try Row.fetchAll(
            connection,
            sql:
              "SELECT attempt, occurrence, timestamp FROM diagnostic_invocations ORDER BY "
              + "timestamp DESC, attempt ASC LIMIT 100"
          )
          return try rows.map { row in
            let attempt: String? = row["attempt"]
            let occurrence: String? = row["occurrence"]
            let timestamp: Int64? = row["timestamp"]
            guard let attempt, let attemptID = UUID(uuidString: attempt),
              let occurrence, let occurrenceID = UUID(uuidString: occurrence), let timestamp
            else { throw StoreError.unavailable }
            return Invocation(attempt: attemptID, occurrence: occurrenceID, timestamp: timestamp)
          }
        }
      } catch { throw StoreError.unavailable }
    }

    /// Atomically commits the synthetic result and clears only its own intent.
    ///
    /// Fault hooks are for isolated synthetic tests and run before commit.
    func completeStaged(
      _ occurrence: UUID, marker: Int64, failBeforeCommit: Bool = false,
      beforeCommit: @Sendable () throws -> Void = {}
    ) throws
      -> WriteResult
    {
      do {
        return try queue.write { connection in
          let key = occurrence.uuidString
          if let existing = try Int64.fetchOne(
            connection, sql: "SELECT marker FROM diagnostic_results WHERE occurrence = ?",
            arguments: [key])
          {
            return .existing(existing)
          }
          guard
            try String.fetchOne(
              connection, sql: "SELECT occurrence FROM diagnostic_intent WHERE slot = 1")
              == key
          else {
            throw StoreError.unavailable
          }
          try connection.execute(
            sql: "INSERT INTO diagnostic_results (occurrence, marker) VALUES (?, ?)",
            arguments: [key, marker])
          try connection.execute(
            sql: "DELETE FROM diagnostic_intent WHERE slot = 1 AND occurrence = ?", arguments: [key]
          )
          if failBeforeCommit { throw StoreError.unavailable }
          try beforeCommit()
          return .inserted
        }
      } catch { throw StoreError.unavailable }
    }

  }
#endif
