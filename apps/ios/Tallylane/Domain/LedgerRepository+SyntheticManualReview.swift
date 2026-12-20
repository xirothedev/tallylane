import Foundation
import GRDB

#if DEBUG
  extension LedgerRepository {
    struct SyntheticDecisionCandidate {
      let id: UUID
      let version: Int64
      let before: LedgerValue
      let beforeBytes: Data
    }
    struct SyntheticDecisionPreview {
      let reviewID: UUID
      let after: LedgerValue
      let candidates: [SyntheticDecisionCandidate]
      let generation: String
      let snapshot: Data
      let namespace: Data?
      let eventID: Data?
    }
    struct SyntheticObservation {
      let interpretation: LedgerValue
      let namespace: [UInt8]?
      let eventID: [UInt8]?
    }

    func stageSyntheticManualReview(
      id: UUID, event: DuplicateReview.Event, candidates: [DuplicateReview.Candidate]
    ) throws {
      guard event.origin == .manual, !candidates.isEmpty,
        Set(candidates.map(\.id)).count == candidates.count
      else { throw RepositoryError.invalidReview }
      let data = try encode(event.interpretation)
      let namespace = event.evidence.map { Data($0.identity.namespace.syntheticBytes) }
      let eventID = event.evidence.map { Data($0.identity.eventID.syntheticBytes) }
      do {
        try queue.write { connection in
          let used =
            try Int.fetchOne(
              connection,
              sql:
                "SELECT (SELECT COUNT(*) FROM pending_reviews WHERE id = ?) + (SELECT "
                + "COUNT(*) FROM owned_observations WHERE id = ?)",
              arguments: [id.uuidString, id.uuidString]) ?? 0
          guard used == 0 else { throw RepositoryError.conflict }
          try connection.execute(
            sql:
              "INSERT INTO manual_reviews (id, generation, snapshot, namespace, event_id) "
              + "VALUES (?, ?, ?, ?, ?)",
            arguments: [id.uuidString, UUID().uuidString, data, namespace, eventID])
          for candidate in candidates {
            guard
              let row = try Row.fetchOne(
                connection, sql: "SELECT version, value FROM records WHERE id = ?",
                arguments: [candidate.id.uuidString])
            else { throw RepositoryError.conflict }
            let version: Int64 = row["version"]
            let bytes: Data = row["value"]
            guard version == candidate.version,
              try JSONDecoder().decode(LedgerValue.self, from: bytes) == candidate.value
            else { throw RepositoryError.conflict }
            try connection.execute(
              sql:
                "INSERT INTO pending_candidates (review_id, transaction_id, version) VALUES "
                + "(?, ?, ?)",
              arguments: [id.uuidString, candidate.id.uuidString, candidate.version])
          }
        }
      } catch let error as RepositoryError { throw error } catch {
        throw RepositoryError.storageFailure
      }
    }

    func previewSyntheticManualReview(id: UUID) throws -> SyntheticDecisionPreview {
      let (pending, links) = try queue.read { connection in
        let pending = try Row.fetchOne(
          connection,
          sql: "SELECT generation, snapshot, namespace, event_id FROM manual_reviews WHERE id = ?",
          arguments: [id.uuidString])
        let links = try Row.fetchAll(
          connection,
          sql:
            "SELECT c.transaction_id, c.version, r.version AS current_version, r.value FROM "
            + "pending_candidates c LEFT JOIN records r ON r.id = c.transaction_id WHERE "
            + "c.review_id = ? ORDER BY c.transaction_id",
          arguments: [id.uuidString])
        return (pending, links)
      }
      guard let pending, !links.isEmpty else { throw RepositoryError.conflict }
      let candidates = try links.map { row in
        let text: String = row["transaction_id"]
        let version: Int64 = row["version"]
        let current: Int64? = row["current_version"]
        let bytes: Data? = row["value"]
        guard let id = UUID(uuidString: text), let bytes, current == version else {
          throw RepositoryError.conflict
        }
        return SyntheticDecisionCandidate(
          id: id, version: version, before: try decode(bytes), beforeBytes: bytes)
      }
      let bytes: Data = pending["snapshot"]
      return SyntheticDecisionPreview(
        reviewID: id, after: try decode(bytes), candidates: candidates,
        generation: pending["generation"], snapshot: bytes, namespace: pending["namespace"],
        eventID: pending["event_id"])
    }

    func commitSyntheticOverwrite(
      _ preview: SyntheticDecisionPreview, candidateID: UUID, origin: String, at time: Date
    ) throws {
      guard !origin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        time.timeIntervalSince1970.isFinite
      else { throw RepositoryError.invalidReview }
      guard let candidate = preview.candidates.first(where: { $0.id == candidateID }) else {
        throw RepositoryError.conflict
      }
      let (next, overflow) = candidate.version.addingReportingOverflow(1)
      guard !overflow else { throw Spending.CalculationError.overflow }
      do {
        try queue.write { connection in
          try Self.validateSyntheticPreview(preview, connection: connection)
          try connection.execute(
            sql: "UPDATE records SET value = ?, version = ? WHERE id = ?",
            arguments: [preview.snapshot, next, candidateID.uuidString])
          try connection.execute(
            sql: "INSERT INTO revisions VALUES (?, ?, ?, ?, ?, ?)",
            arguments: [
              candidateID.uuidString, next, candidate.beforeBytes, preview.snapshot, origin,
              time.timeIntervalSince1970,
            ])
          try Self.insertSyntheticObservation(preview, owner: candidateID, connection: connection)
          try Self.consumeSyntheticManualReview(preview.reviewID, connection: connection)
        }
      } catch let error as RepositoryError { throw error } catch {
        throw RepositoryError.storageFailure
      }
    }

    func commitSyntheticSeparate(_ preview: SyntheticDecisionPreview, newID: UUID) throws {
      do {
        try queue.write { connection in
          try Self.validateSyntheticPreview(preview, connection: connection)
          let used =
            try Int.fetchOne(
              connection,
              sql:
                "SELECT (SELECT COUNT(*) FROM records WHERE id = ?) + (SELECT COUNT(*) FROM "
                + "tombstones WHERE id = ?)",
              arguments: [newID.uuidString, newID.uuidString]) ?? 0
          guard used == 0 else { throw RepositoryError.conflict }
          try connection.execute(
            sql: "INSERT INTO records (id, version, value) VALUES (?, 1, ?)",
            arguments: [newID.uuidString, preview.snapshot])
          try Self.insertSyntheticObservation(preview, owner: newID, connection: connection)
          for candidate in preview.candidates {
            try connection.execute(
              sql: "INSERT INTO match_links VALUES (?, ?, 'possibleDoubleCounting')",
              arguments: [newID.uuidString, candidate.id.uuidString])
          }
          try Self.consumeSyntheticManualReview(preview.reviewID, connection: connection)
        }
      } catch let error as RepositoryError { throw error } catch {
        throw RepositoryError.storageFailure
      }
    }

    /// Cancellation does nothing.
    ///
    /// Explicit discard removes only the independent pending input.
    func discardSyntheticManualReview(id: UUID) throws {
      try queue.write { connection in
        guard
          try String.fetchOne(
            connection, sql: "SELECT id FROM manual_reviews WHERE id = ?",
            arguments: [id.uuidString])
            != nil
        else { throw RepositoryError.missing }
        try Self.consumeSyntheticManualReview(id, connection: connection)
      }
    }

    func syntheticObservations(owner: UUID) throws -> [SyntheticObservation] {
      let rows = try queue.read { connection in
        try Row.fetchAll(
          connection,
          sql:
            "SELECT snapshot, namespace, event_id FROM owned_observations WHERE owner_id = ? "
            + "ORDER BY id",
          arguments: [owner.uuidString])
      }
      return try rows.map { row in
        let snapshot: Data = row["snapshot"]
        let namespace: Data? = row["namespace"]
        let eventID: Data? = row["event_id"]
        return SyntheticObservation(
          interpretation: try decode(snapshot), namespace: namespace.map(Array.init),
          eventID: eventID.map(Array.init))
      }
    }

    func syntheticPossibleMatches(owner: UUID) throws -> [UUID] {
      let values = try queue.read { connection in
        try String.fetchAll(
          connection,
          sql:
            "SELECT candidate_id FROM match_links WHERE owner_id = ? AND warning = "
            + "'possibleDoubleCounting' ORDER BY candidate_id",
          arguments: [owner.uuidString])
      }
      return try values.map {
        guard let id = UUID(uuidString: $0) else { throw RepositoryError.incompatibleSchema }
        return id
      }
    }

    static func validateSyntheticPreview(
      _ preview: SyntheticDecisionPreview, connection: Database
    )
      throws
    {
      guard
        let row = try Row.fetchOne(
          connection,
          sql: "SELECT generation, snapshot, namespace, event_id FROM manual_reviews WHERE id = ?",
          arguments: [preview.reviewID.uuidString])
      else { throw RepositoryError.conflict }
      let generation: String = row["generation"]
      let snapshot: Data = row["snapshot"]
      let namespace: Data? = row["namespace"]
      let eventID: Data? = row["event_id"]
      guard generation == preview.generation, snapshot == preview.snapshot,
        namespace == preview.namespace, eventID == preview.eventID
      else { throw RepositoryError.conflict }
      let links = try Row.fetchAll(
        connection,
        sql:
          "SELECT c.transaction_id, c.version, r.version AS current_version, r.value FROM "
          + "pending_candidates c LEFT JOIN records r ON r.id = c.transaction_id WHERE "
          + "c.review_id = ? ORDER BY c.transaction_id",
        arguments: [preview.reviewID.uuidString])
      guard links.count == preview.candidates.count, !links.isEmpty else {
        throw RepositoryError.conflict
      }
      for (row, candidate) in zip(links, preview.candidates) {
        let id: String = row["transaction_id"]
        let version: Int64 = row["version"]
        let current: Int64? = row["current_version"]
        let bytes: Data? = row["value"]
        guard id == candidate.id.uuidString, version == candidate.version,
          current == candidate.version, bytes == candidate.beforeBytes
        else { throw RepositoryError.conflict }
      }
    }

    static func insertSyntheticObservation(
      _ preview: SyntheticDecisionPreview, owner: UUID, connection: Database
    ) throws {
      try connection.execute(
        sql: "INSERT INTO owned_observations VALUES (?, ?, ?, ?, ?)",
        arguments: [
          preview.reviewID.uuidString, owner.uuidString, preview.snapshot, preview.namespace,
          preview.eventID,
        ])
    }

    static func consumeSyntheticManualReview(_ id: UUID, connection: Database) throws {
      try connection.execute(
        sql: "DELETE FROM pending_candidates WHERE review_id = ?", arguments: [id.uuidString])
      try connection.execute(
        sql: "DELETE FROM manual_reviews WHERE id = ?", arguments: [id.uuidString])
    }
  }
#endif
