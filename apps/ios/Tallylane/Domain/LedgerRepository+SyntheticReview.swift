import Foundation
import GRDB

#if DEBUG
  extension LedgerRepository {
    struct SyntheticCandidateLink {
      let id: UUID
      let version: Int64
    }
    struct SyntheticPending {
      let origin: DuplicateReview.Origin
      let interpretation: LedgerValue
      let candidates: [SyntheticCandidateLink]
      let namespace: [UInt8]?
      let eventID: [UInt8]?

      var candidateIDs: [UUID] { candidates.map(\.id) }
    }

    func stageSyntheticReview(
      id: UUID, event: DuplicateReview.Event, candidates: [DuplicateReview.Candidate]
    ) throws {
      guard event.origin == .automatic, !candidates.isEmpty,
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
                "SELECT (SELECT COUNT(*) FROM manual_reviews WHERE id = ?) + (SELECT COUNT(*) "
                + "FROM owned_observations WHERE id = ?)",
              arguments: [id.uuidString, id.uuidString]) ?? 0
          guard used == 0 else { throw RepositoryError.conflict }
          try connection.execute(
            sql:
              "INSERT INTO pending_reviews (id, origin, snapshot, namespace, event_id) VALUES "
              + "(?, 'automatic', ?, ?, ?)",
            arguments: [id.uuidString, data, namespace, eventID])
          for candidate in candidates {
            guard
              let row = try Row.fetchOne(
                connection, sql: "SELECT version, value FROM records WHERE id = ?",
                arguments: [candidate.id.uuidString])
            else { throw RepositoryError.conflict }
            let currentVersion: Int64 = row["version"]
            let currentData: Data = row["value"]
            let currentValue = try JSONDecoder().decode(LedgerValue.self, from: currentData)
            guard currentVersion == candidate.version, currentValue == candidate.value else {
              throw RepositoryError.conflict
            }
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

    func syntheticReview(id: UUID) throws -> SyntheticPending? {
      try readSyntheticReview(id: id, manual: false)
    }

    func syntheticManualReview(id: UUID) throws -> SyntheticPending? {
      try readSyntheticReview(id: id, manual: true)
    }

    private func readSyntheticReview(id: UUID, manual: Bool) throws -> SyntheticPending? {
      let (row, links) = try queue.read { connection in
        let sql =
          manual
          ? "SELECT 'manual' AS origin, snapshot, namespace, event_id FROM manual_reviews WHERE "
            + "id = ?"
          : "SELECT origin, snapshot, namespace, event_id FROM pending_reviews WHERE id = ?"
        let row = try Row.fetchOne(connection, sql: sql, arguments: [id.uuidString])
        let links = try Row.fetchAll(
          connection,
          sql:
            "SELECT transaction_id, version FROM pending_candidates WHERE review_id = ? ORDER "
            + "BY transaction_id",
          arguments: [id.uuidString])
        return (row, links)
      }
      guard let row else { return nil }
      let origin: String = row["origin"]
      guard origin == (manual ? "manual" : "automatic") else {
        throw RepositoryError.incompatibleSchema
      }
      let snapshot: Data = row["snapshot"]
      let namespace: Data? = row["namespace"]
      let eventID: Data? = row["event_id"]
      let candidates = try links.map { link in
        let text: String = link["transaction_id"]
        let version: Int64 = link["version"]
        guard let id = UUID(uuidString: text), version > 0 else {
          throw RepositoryError.incompatibleSchema
        }
        return SyntheticCandidateLink(id: id, version: version)
      }
      return SyntheticPending(
        origin: manual ? .manual : .automatic, interpretation: try decode(snapshot),
        candidates: candidates,
        namespace: namespace.map(Array.init), eventID: eventID.map(Array.init))
    }

    /// Removes an unresolved synthetic automatic review, not a manual cancel plan.
    func discardSyntheticReview(id: UUID) throws {
      try queue.write { connection in
        guard
          try String.fetchOne(
            connection, sql: "SELECT id FROM pending_reviews WHERE id = ?",
            arguments: [id.uuidString])
            != nil
        else { throw RepositoryError.missing }
        try connection.execute(
          sql: "DELETE FROM pending_candidates WHERE review_id = ?", arguments: [id.uuidString])
        try connection.execute(
          sql: "DELETE FROM pending_reviews WHERE id = ?", arguments: [id.uuidString])
      }
    }
  }
#endif
