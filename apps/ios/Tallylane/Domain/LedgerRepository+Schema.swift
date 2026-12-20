import Foundation
import GRDB

#if DEBUG
  extension LedgerRepository {
    static let pendingReviewsDDL =
      "CREATE TABLE pending_reviews (id TEXT PRIMARY KEY NOT NULL, origin TEXT NOT NULL CHECK "
      + "(origin = 'automatic'), snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK "
      + "((namespace IS NULL AND event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT "
      + "NULL)))"
    static let pendingCandidatesDDL =
      "CREATE TABLE pending_candidates (review_id TEXT NOT NULL, transaction_id TEXT NOT NULL, "
      + "version INTEGER NOT NULL CHECK (version > 0), PRIMARY KEY (review_id, transaction_id))"
    static let manualReviewsDDL =
      "CREATE TABLE manual_reviews (id TEXT PRIMARY KEY NOT NULL, generation TEXT NOT NULL, "
      + "snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK ((namespace IS NULL AND "
      + "event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT NULL)))"
    static let ownedObservationsDDL =
      "CREATE TABLE owned_observations (id TEXT PRIMARY KEY NOT NULL, owner_id TEXT NOT NULL, "
      + "snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK ((namespace IS NULL AND "
      + "event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT NULL)))"
    static let matchLinksDDL =
      "CREATE TABLE match_links (owner_id TEXT NOT NULL, candidate_id TEXT NOT NULL, warning "
      + "TEXT NOT NULL CHECK (warning = 'possibleDoubleCounting'), PRIMARY KEY (owner_id, "
      + "candidate_id))"
    static let editorEntriesDDL =
      "CREATE TABLE editor_entries (id TEXT NOT NULL, version INTEGER NOT NULL CHECK (version "
      + ">= 0), payload BLOB NOT NULL, PRIMARY KEY (id, version))"

    static func validateSyntheticSchema(_ connection: Database, version: Int) throws {
      var expected = [
        "records":
          "CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value "
          + "BLOB NOT NULL)",
        "revisions":
          "CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value "
          + "BLOB NOT NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL "
          + "CHECK(length(origin) > 0), time REAL NOT NULL, PRIMARY KEY(id, version))",
        "tombstones": "CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL)",
      ]
      if version >= 2 {
        expected["pending_reviews"] = pendingReviewsDDL
        expected["pending_candidates"] = pendingCandidatesDDL
      }
      if version >= 3 {
        expected["manual_reviews"] = manualReviewsDDL
        expected["owned_observations"] = ownedObservationsDDL
        expected["match_links"] = matchLinksDDL
      }
      if version >= 4 { expected["editor_entries"] = editorEntriesDDL }
      let names = try String.fetchAll(
        connection,
        sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")
      guard Set(names) == Set(expected.keys) else { throw RepositoryError.incompatibleSchema }
      let unexpected =
        try Int.fetchOne(
          connection,
          sql:
            "SELECT COUNT(*) FROM sqlite_master WHERE type IN ('view', 'trigger') OR (type = "
            + "'index' AND sql IS NOT NULL)"
        ) ?? 0
      guard unexpected == 0 else { throw RepositoryError.incompatibleSchema }
      for (name, ddl) in expected {
        guard
          let actual = try String.fetchOne(
            connection, sql: "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
            arguments: [name]),
          normalizedDDL(actual) == normalizedDDL(ddl)
        else { throw RepositoryError.incompatibleSchema }
      }
    }

    static func normalizedDDL(_ sql: String) -> String {
      var result = ""
      var quote: Character?
      for character in sql {
        if let active = quote {
          result.append(character)
          if character == active { quote = nil }
        } else if character == "'" || character == "\"" {
          quote = character
          result.append(character)
        } else if !character.isWhitespace {
          result.append(character)
        }
      }
      return result.trimmingCharacters(in: CharacterSet(charactersIn: ";"))
    }
  }
#endif

#if DEBUG
  extension LedgerRepository {
    static func migrateSyntheticSchema(
      _ connection: Database, version: Int, injectMigrationFailureAt: Int?
    ) throws {
      if version == 0 || version == 1 {
        try validateSyntheticSchema(connection, version: 1)
        try connection.execute(sql: pendingReviewsDDL)
        try connection.execute(sql: pendingCandidatesDDL)
        try connection.execute(sql: "PRAGMA user_version = 2")
      } else if version == 2 {
        try validateSyntheticSchema(connection, version: 2)
      } else {
        try validateSyntheticSchema(connection, version: version)
      }
      if version < 3 {
        try connection.execute(sql: manualReviewsDDL)
        if injectMigrationFailureAt == 1 { throw RepositoryError.storageFailure }
        try connection.execute(sql: ownedObservationsDDL)
        if injectMigrationFailureAt == 2 { throw RepositoryError.storageFailure }
        try connection.execute(sql: matchLinksDDL)
        if injectMigrationFailureAt == 3 { throw RepositoryError.storageFailure }
        try connection.execute(sql: "PRAGMA user_version = 3")
        if injectMigrationFailureAt == 4 { throw RepositoryError.storageFailure }
      }
      if version < 4 {
        try connection.execute(sql: editorEntriesDDL)
        if injectMigrationFailureAt == 5 { throw RepositoryError.storageFailure }
        try connection.execute(sql: "PRAGMA user_version = 4")
        if injectMigrationFailureAt == 6 { throw RepositoryError.storageFailure }
      }
    }
  }
#endif
