import Foundation
import GRDB

#if DEBUG
  extension LedgerRepository {
    struct EditorSnapshot {
      let drafts: [SyntheticManualEntry.DraftRecord]
      let records: [SyntheticManualEntry.Record]
    }

    func editorSnapshot() throws -> EditorSnapshot {
      try queue.read { connection in
        let decoder = JSONDecoder()
        let draftRows = try Data.fetchAll(
          connection,
          sql: "SELECT payload FROM editor_entries WHERE version = 0 ORDER BY rowid")
        let drafts = try draftRows.map {
          try decoder.decode(SyntheticManualEntry.DraftRecord.self, from: $0)
        }
        let rows = try Row.fetchAll(
          connection,
          sql: """
            SELECT r.id, r.value, r.version, e.payload
            FROM records r JOIN editor_entries e ON r.id = e.id AND r.version = e.version
            ORDER BY r.rowid
            """)
        let records = try rows.map { row in
          try editorRecord(row, connection: connection, decoder: decoder)
        }
        return EditorSnapshot(drafts: drafts, records: records)
      }
    }

    private func editorRecord(
      _ row: Row, connection: Database, decoder: JSONDecoder
    ) throws -> SyntheticManualEntry.Record {
      let key: String = row["id"]
      guard let id = UUID(uuidString: key) else { throw RepositoryError.incompatibleSchema }
      let payload: Data = row["payload"]
      let bytes: Data = row["value"]
      let version: Int64 = row["version"]
      let draft = try decoder.decode(SyntheticManualEntry.Draft.self, from: payload)
      let value = try decode(bytes)
      guard try draft.ledgerValue() == value else { throw RepositoryError.incompatibleSchema }
      let revisions = try editorRevisions(key: key, connection: connection, decoder: decoder)
      let links = try String.fetchAll(
        connection,
        sql: "SELECT candidate_id FROM match_links WHERE owner_id = ? ORDER BY candidate_id",
        arguments: [key]
      ).compactMap(UUID.init(uuidString:))
      return .init(
        id: id, draft: draft, reviewed: try draft.reviewed(), value: value,
        version: version, revisions: revisions, possibleDuplicateOf: links)
    }

    private func editorRevisions(
      key: String, connection: Database, decoder: JSONDecoder
    ) throws -> [SyntheticManualEntry.Revision] {
      let revisionRows = try Row.fetchAll(
        connection,
        sql: """
          SELECT r.before_value, r.after_value, r.origin, r.time,
                 before.payload AS before_draft, after.payload AS after_draft
          FROM revisions r
          JOIN editor_entries before ON before.id = r.id AND before.version = r.version - 1
          JOIN editor_entries after ON after.id = r.id AND after.version = r.version
          WHERE r.id = ? ORDER BY r.version
          """, arguments: [key])
      return try revisionRows.map { revision -> SyntheticManualEntry.Revision in
        let time: Double = revision["time"]
        return .init(
          before: try decode(revision["before_value"]),
          after: try decode(revision["after_value"]),
          beforeDraft: try decoder.decode(
            SyntheticManualEntry.Draft.self, from: revision["before_draft"]),
          afterDraft: try decoder.decode(
            SyntheticManualEntry.Draft.self, from: revision["after_draft"]),
          origin: revision["origin"], time: Date(timeIntervalSince1970: time))
      }
    }

    func saveEditorDraft(_ draft: SyntheticManualEntry.DraftRecord, replacing: UUID?) throws {
      let bytes = try JSONEncoder().encode(draft)
      try queue.write { connection in
        try Self.checkEditorDraft(draft.id, revision: replacing, connection: connection)
        try Self.checkPhotoOwnership(
          draft.draft.photoFingerprints, recordID: draft.id, completing: nil, connection: connection
        )
        try connection.execute(
          sql: """
            INSERT INTO editor_entries (id, version, payload) VALUES (?, 0, ?)
            ON CONFLICT(id, version) DO UPDATE SET payload = excluded.payload
            """, arguments: [draft.id.uuidString, bytes])
      }
    }

    func insertShortcutPhotoDraft(_ draft: SyntheticManualEntry.DraftRecord, fingerprint: String)
      throws -> UUID?
    {
      let bytes = try JSONEncoder().encode(draft)
      return try queue.write { connection in
        if let match = try Self.editorPhotoMatch(fingerprint, connection: connection) {
          let version: Int64 = match["version"]
          if version > 0 { return nil }
          let payload: Data = match["payload"]
          var saved = try JSONDecoder().decode(SyntheticManualEntry.DraftRecord.self, from: payload)
          if saved.shortcutReviewRequested != true {
            saved.shortcutReviewRequested = true
            try Self.updateEditorDraft(saved, connection: connection)
          }
          return saved.id
        }
        try connection.execute(
          sql: "INSERT INTO editor_entries (id, version, payload) VALUES (?, 0, ?)",
          arguments: [draft.id.uuidString, bytes])
        return draft.id
      }
    }

    func takeEditorShortcutReview(id: UUID) throws -> SyntheticManualEntry.DraftRecord? {
      try queue.write { connection in
        guard
          let payload = try Data.fetchOne(
            connection, sql: "SELECT payload FROM editor_entries WHERE id = ? AND version = 0",
            arguments: [id.uuidString])
        else { return nil }
        var draft = try JSONDecoder().decode(SyntheticManualEntry.DraftRecord.self, from: payload)
        guard draft.shortcutReviewRequested == true else { return nil }
        draft.shortcutReviewRequested = nil
        try Self.updateEditorDraft(draft, connection: connection)
        return draft
      }
    }

    private static func updateEditorDraft(
      _ draft: SyntheticManualEntry.DraftRecord, connection: Database
    ) throws {
      let payload = try JSONEncoder().encode(draft)
      try connection.execute(
        sql: "UPDATE editor_entries SET payload = ? WHERE id = ? AND version = 0",
        arguments: [payload, draft.id.uuidString])
    }

    private static func checkPhotoOwnership(
      _ fingerprints: [String]?, recordID: UUID, completing: UUID?, connection: Database
    ) throws {
      for fingerprint in fingerprints ?? [] {
        guard
          try editorPhotoMatch(
            fingerprint, except: recordID, completing: completing, connection: connection) == nil
        else { throw RepositoryError.photoAlreadyCaptured }
      }
    }

    private static func editorPhotoMatch(
      _ fingerprint: String, except: UUID? = nil, completing: UUID? = nil, connection: Database
    ) throws -> Row? {
      // Fingerprints belong to active source provenance. Historical snapshots
      // and deletion tombstones do not claim a new import.
      try Row.fetchOne(
        connection,
        sql: """
          SELECT e.version, e.payload FROM editor_entries e
          LEFT JOIN records r ON r.id = e.id AND r.version = e.version
          WHERE (e.version = 0 OR r.id IS NOT NULL) AND e.id NOT IN (?, ?)
          AND EXISTS (
            SELECT 1 FROM json_each(CAST(e.payload AS TEXT),
              CASE WHEN e.version = 0 THEN '$.draft.photoFingerprints'
                ELSE '$.photoFingerprints' END)
            WHERE value = ?
          )
          ORDER BY e.version DESC LIMIT 1
          """, arguments: [except?.uuidString ?? "", completing?.uuidString ?? "", fingerprint])
    }

    func deleteEditorDraft(id: UUID, revision: UUID) throws {
      try queue.write { connection in
        try Self.checkEditorDraft(id, revision: revision, connection: connection)
        try connection.execute(
          sql: "DELETE FROM editor_entries WHERE id = ? AND version = 0",
          arguments: [id.uuidString])
      }
    }

    func writeEditorRecord(
      _ record: SyntheticManualEntry.Record, replacing: Int64?,
      completing: SyntheticManualEntry.DraftRecord?, matches: [(id: UUID, version: Int64)] = []
    ) throws {
      let key = record.id.uuidString
      let value = try encode(record.value)
      let payload = try JSONEncoder().encode(record.draft)
      try queue.write { connection in
        try Self.prepareEditorWrite(
          record, completing: completing, matches: matches, connection: connection)
        if let replacing {
          try Self.replaceEditorRecord(
            record, key: key, value: value, replacing: replacing, connection: connection)
        } else {
          try Self.insertEditorRecord(
            key: key, value: value, matches: matches, connection: connection)
        }
        try connection.execute(
          sql: "INSERT INTO editor_entries VALUES (?, ?, ?)",
          arguments: [key, record.version, payload])
        if let completing {
          try connection.execute(
            sql: "DELETE FROM editor_entries WHERE id = ? AND version = 0",
            arguments: [completing.id.uuidString])
        }
      }
    }

    private static func prepareEditorWrite(
      _ record: SyntheticManualEntry.Record, completing: SyntheticManualEntry.DraftRecord?,
      matches: [(id: UUID, version: Int64)], connection: Database
    ) throws {
      if let completing {
        try checkEditorDraft(
          completing.id, revision: completing.revision, connection: connection)
      }
      try checkPhotoOwnership(
        record.draft.photoFingerprints, recordID: record.id, completing: completing?.id,
        connection: connection)
      for match in matches {
        let version = try Int64.fetchOne(
          connection,
          sql: "SELECT version FROM records WHERE id = ?", arguments: [match.id.uuidString])
        guard version == match.version else { throw RepositoryError.conflict }
      }
    }

    private static func replaceEditorRecord(
      _ record: SyntheticManualEntry.Record, key: String, value: Data, replacing: Int64,
      connection: Database
    ) throws {
      guard
        let old = try Row.fetchOne(
          connection,
          sql: "SELECT value FROM records WHERE id = ? AND version = ?",
          arguments: [key, replacing]),
        let revision = record.revisions.last
      else { throw RepositoryError.conflict }
      let before: Data = old["value"]
      try connection.execute(
        sql: "UPDATE records SET value = ?, version = ? WHERE id = ?",
        arguments: [value, record.version, key])
      try connection.execute(
        sql: "INSERT INTO revisions VALUES (?, ?, ?, ?, ?, ?)",
        arguments: [
          key, record.version, before, value, revision.origin,
          revision.time.timeIntervalSince1970,
        ])
    }

    private static func insertEditorRecord(
      key: String, value: Data, matches: [(id: UUID, version: Int64)], connection: Database
    ) throws {
      guard
        try String.fetchOne(
          connection, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
          == nil
      else { throw RepositoryError.deleted }
      try connection.execute(
        sql: "INSERT INTO records (id, version, value) VALUES (?, 1, ?)",
        arguments: [key, value])
      for match in matches {
        try connection.execute(
          sql: "INSERT INTO match_links VALUES (?, ?, 'possibleDoubleCounting')",
          arguments: [key, match.id.uuidString])
      }
    }

    private static func checkEditorDraft(_ id: UUID, revision: UUID?, connection: Database) throws {
      let bytes = try Data.fetchOne(
        connection,
        sql: "SELECT payload FROM editor_entries WHERE id = ? AND version = 0",
        arguments: [id.uuidString])
      let saved = try bytes.map {
        try JSONDecoder().decode(SyntheticManualEntry.DraftRecord.self, from: $0)
      }
      guard saved?.revision == revision else { throw RepositoryError.conflict }
    }
  }
#endif
