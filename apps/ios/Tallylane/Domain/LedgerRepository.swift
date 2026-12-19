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

/// A local-only repository. Not wired to application user data.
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
  private let queue: DatabaseQueue

  #if DEBUG
    /// A point-in-time view of synthetic ledger records, not an estimate registry.
    struct SyntheticForecastLedgerSnapshot {
      let states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
      let currentValues: [SyntheticForecast.Source: LedgerValue]
    }

    struct SyntheticForecastLedgerInputs {
      let period: SyntheticForecastPeriod
      let snapshot: SyntheticForecastLedgerSnapshot
      let actual: [SyntheticForecast.Actual]
      let unavailableSources: [SyntheticForecast.Source]
      let futureDatedSources: [SyntheticForecast.Source]

      var needsReview: Bool { !unavailableSources.isEmpty || !futureDatedSources.isEmpty }

      /// Settlement matching is not wired here, so this cannot emit a forecast total.
      func calculateActuals() throws -> [String: SyntheticForecast.CurrencyResult] {
        try SyntheticForecast.calculate(
          actual: actual, remaining: [], coverageComplete: false, sourceStates: snapshot.states)
      }
    }

    func syntheticForecastLedgerSnapshot(sources: [SyntheticForecast.Source]) throws
      -> SyntheticForecastLedgerSnapshot
    {
      try queue.read { db in
        var states: [SyntheticForecast.Source: SyntheticForecast.SourceState] = [:]
        var values: [SyntheticForecast.Source: LedgerValue] = [:]
        for source in sources {
          guard source.version > 0 else {
            states[source] = .missing
            continue
          }
          let key = source.id.uuidString
          if let row = try Row.fetchOne(
            db, sql: "SELECT version, value FROM records WHERE id = ?", arguments: [key])
          {
            let version: Int64 = row["version"]
            if source.version == version {
              let data: Data = row["value"]
              values[source] = try decode(data)
              states[source] = .current
            } else {
              states[source] = source.version < version ? .stale : .missing
            }
          } else if try String.fetchOne(
            db, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key]) != nil
          {
            states[source] = .deleted
          } else {
            states[source] = .missing
          }
        }
        return SyntheticForecastLedgerSnapshot(states: states, currentValues: values)
      }
    }

    /// Derives unlinked actuals from the same synthetic snapshot and reporting month.
    func syntheticForecastLedgerInputs(
      sources: [SyntheticForecast.Source], period: SyntheticForecastPeriod
    ) throws -> SyntheticForecastLedgerInputs {
      let snapshot = try syntheticForecastLedgerSnapshot(sources: sources)
      var actual: [SyntheticForecast.Actual] = []
      var unavailable: [SyntheticForecast.Source] = []
      var future: [SyntheticForecast.Source] = []
      var seen = Set<SyntheticForecast.Source>()
      for source in sources where seen.insert(source).inserted {
        guard snapshot.states[source] == .current, let value = snapshot.currentValues[source] else {
          unavailable.append(source)
          continue
        }
        guard period.contains(value.occurredAt) else { continue }
        guard value.occurredAt <= period.asOf else {
          future.append(source)
          continue
        }
        actual.append(
          SyntheticForecast.Actual(
            id: source.id,
            entry: Spending.Entry(
              amount: try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode),
              direction: value.direction == .outflow ? .outflow : .inflow,
              meaning: spendingMeaning(value.meaning),
              amountConfirmed: value.amountConfirmed && value.minorUnits > 0,
              directionConfirmed: value.directionConfirmed,
              meaningConfirmed: value.meaningConfirmed, category: value.category),
            settledOccurrence: nil, sources: [source]))
      }
      return SyntheticForecastLedgerInputs(
        period: period, snapshot: snapshot, actual: actual, unavailableSources: unavailable,
        futureDatedSources: future)
    }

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
        try queue.write { db in
          let used =
            try Int.fetchOne(
              db,
              sql:
                "SELECT (SELECT COUNT(*) FROM manual_reviews WHERE id = ?) + (SELECT COUNT(*) FROM owned_observations WHERE id = ?)",
              arguments: [id.uuidString, id.uuidString]) ?? 0
          guard used == 0 else { throw RepositoryError.conflict }
          try db.execute(
            sql:
              "INSERT INTO pending_reviews (id, origin, snapshot, namespace, event_id) VALUES (?, 'automatic', ?, ?, ?)",
            arguments: [id.uuidString, data, namespace, eventID])
          for candidate in candidates {
            guard
              let row = try Row.fetchOne(
                db, sql: "SELECT version, value FROM records WHERE id = ?",
                arguments: [candidate.id.uuidString])
            else { throw RepositoryError.conflict }
            let currentVersion: Int64 = row["version"]
            let currentData: Data = row["value"]
            let currentValue = try JSONDecoder().decode(LedgerValue.self, from: currentData)
            guard currentVersion == candidate.version, currentValue == candidate.value else {
              throw RepositoryError.conflict
            }
            try db.execute(
              sql:
                "INSERT INTO pending_candidates (review_id, transaction_id, version) VALUES (?, ?, ?)",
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
      let (row, links) = try queue.read { db in
        let sql =
          manual
          ? "SELECT 'manual' AS origin, snapshot, namespace, event_id FROM manual_reviews WHERE id = ?"
          : "SELECT origin, snapshot, namespace, event_id FROM pending_reviews WHERE id = ?"
        let row = try Row.fetchOne(db, sql: sql, arguments: [id.uuidString])
        let links = try Row.fetchAll(
          db,
          sql:
            "SELECT transaction_id, version FROM pending_candidates WHERE review_id = ? ORDER BY transaction_id",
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
      try queue.write { db in
        guard
          try String.fetchOne(
            db, sql: "SELECT id FROM pending_reviews WHERE id = ?", arguments: [id.uuidString])
            != nil
        else { throw RepositoryError.missing }
        try db.execute(
          sql: "DELETE FROM pending_candidates WHERE review_id = ?", arguments: [id.uuidString])
        try db.execute(sql: "DELETE FROM pending_reviews WHERE id = ?", arguments: [id.uuidString])
      }
    }

    struct SyntheticDecisionCandidate {
      let id: UUID
      let version: Int64
      let before: LedgerValue
      fileprivate let beforeBytes: Data
    }
    struct SyntheticDecisionPreview {
      let reviewID: UUID
      let after: LedgerValue
      let candidates: [SyntheticDecisionCandidate]
      fileprivate let generation: String
      fileprivate let snapshot: Data
      fileprivate let namespace: Data?
      fileprivate let eventID: Data?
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
        try queue.write { db in
          let used =
            try Int.fetchOne(
              db,
              sql:
                "SELECT (SELECT COUNT(*) FROM pending_reviews WHERE id = ?) + (SELECT COUNT(*) FROM owned_observations WHERE id = ?)",
              arguments: [id.uuidString, id.uuidString]) ?? 0
          guard used == 0 else { throw RepositoryError.conflict }
          try db.execute(
            sql:
              "INSERT INTO manual_reviews (id, generation, snapshot, namespace, event_id) VALUES (?, ?, ?, ?, ?)",
            arguments: [id.uuidString, UUID().uuidString, data, namespace, eventID])
          for candidate in candidates {
            guard
              let row = try Row.fetchOne(
                db, sql: "SELECT version, value FROM records WHERE id = ?",
                arguments: [candidate.id.uuidString])
            else { throw RepositoryError.conflict }
            let version: Int64 = row["version"]
            let bytes: Data = row["value"]
            guard version == candidate.version,
              try JSONDecoder().decode(LedgerValue.self, from: bytes) == candidate.value
            else { throw RepositoryError.conflict }
            try db.execute(
              sql:
                "INSERT INTO pending_candidates (review_id, transaction_id, version) VALUES (?, ?, ?)",
              arguments: [id.uuidString, candidate.id.uuidString, candidate.version])
          }
        }
      } catch let error as RepositoryError { throw error } catch {
        throw RepositoryError.storageFailure
      }
    }

    func previewSyntheticManualReview(id: UUID) throws -> SyntheticDecisionPreview {
      let (pending, links) = try queue.read { db in
        let pending = try Row.fetchOne(
          db,
          sql: "SELECT generation, snapshot, namespace, event_id FROM manual_reviews WHERE id = ?",
          arguments: [id.uuidString])
        let links = try Row.fetchAll(
          db,
          sql:
            "SELECT c.transaction_id, c.version, r.version AS current_version, r.value FROM pending_candidates c LEFT JOIN records r ON r.id = c.transaction_id WHERE c.review_id = ? ORDER BY c.transaction_id",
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
        try queue.write { db in
          try Self.validateSyntheticPreview(preview, db: db)
          try db.execute(
            sql: "UPDATE records SET value = ?, version = ? WHERE id = ?",
            arguments: [preview.snapshot, next, candidateID.uuidString])
          try db.execute(
            sql: "INSERT INTO revisions VALUES (?, ?, ?, ?, ?, ?)",
            arguments: [
              candidateID.uuidString, next, candidate.beforeBytes, preview.snapshot, origin,
              time.timeIntervalSince1970,
            ])
          try Self.insertSyntheticObservation(preview, owner: candidateID, db: db)
          try Self.consumeSyntheticManualReview(preview.reviewID, db: db)
        }
      } catch let error as RepositoryError { throw error } catch {
        throw RepositoryError.storageFailure
      }
    }

    func commitSyntheticSeparate(_ preview: SyntheticDecisionPreview, newID: UUID) throws {
      do {
        try queue.write { db in
          try Self.validateSyntheticPreview(preview, db: db)
          let used =
            try Int.fetchOne(
              db,
              sql:
                "SELECT (SELECT COUNT(*) FROM records WHERE id = ?) + (SELECT COUNT(*) FROM tombstones WHERE id = ?)",
              arguments: [newID.uuidString, newID.uuidString]) ?? 0
          guard used == 0 else { throw RepositoryError.conflict }
          try db.execute(
            sql: "INSERT INTO records (id, version, value) VALUES (?, 1, ?)",
            arguments: [newID.uuidString, preview.snapshot])
          try Self.insertSyntheticObservation(preview, owner: newID, db: db)
          for candidate in preview.candidates {
            try db.execute(
              sql: "INSERT INTO match_links VALUES (?, ?, 'possibleDoubleCounting')",
              arguments: [newID.uuidString, candidate.id.uuidString])
          }
          try Self.consumeSyntheticManualReview(preview.reviewID, db: db)
        }
      } catch let error as RepositoryError { throw error } catch {
        throw RepositoryError.storageFailure
      }
    }

    /// Cancellation does nothing. Explicit discard removes only the independent pending input.
    func discardSyntheticManualReview(id: UUID) throws {
      try queue.write { db in
        guard
          try String.fetchOne(
            db, sql: "SELECT id FROM manual_reviews WHERE id = ?", arguments: [id.uuidString])
            != nil
        else { throw RepositoryError.missing }
        try Self.consumeSyntheticManualReview(id, db: db)
      }
    }

    func syntheticObservations(owner: UUID) throws -> [SyntheticObservation] {
      let rows = try queue.read { db in
        try Row.fetchAll(
          db,
          sql:
            "SELECT snapshot, namespace, event_id FROM owned_observations WHERE owner_id = ? ORDER BY id",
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
      let values = try queue.read { db in
        try String.fetchAll(
          db,
          sql:
            "SELECT candidate_id FROM match_links WHERE owner_id = ? AND warning = 'possibleDoubleCounting' ORDER BY candidate_id",
          arguments: [owner.uuidString])
      }
      return try values.map {
        guard let id = UUID(uuidString: $0) else { throw RepositoryError.incompatibleSchema }
        return id
      }
    }

    private static func validateSyntheticPreview(_ preview: SyntheticDecisionPreview, db: Database)
      throws
    {
      guard
        let row = try Row.fetchOne(
          db,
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
        db,
        sql:
          "SELECT c.transaction_id, c.version, r.version AS current_version, r.value FROM pending_candidates c LEFT JOIN records r ON r.id = c.transaction_id WHERE c.review_id = ? ORDER BY c.transaction_id",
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

    private static func insertSyntheticObservation(
      _ preview: SyntheticDecisionPreview, owner: UUID, db: Database
    ) throws {
      try db.execute(
        sql: "INSERT INTO owned_observations VALUES (?, ?, ?, ?, ?)",
        arguments: [
          preview.reviewID.uuidString, owner.uuidString, preview.snapshot, preview.namespace,
          preview.eventID,
        ])
    }

    private static func consumeSyntheticManualReview(_ id: UUID, db: Database) throws {
      try db.execute(
        sql: "DELETE FROM pending_candidates WHERE review_id = ?", arguments: [id.uuidString])
      try db.execute(sql: "DELETE FROM manual_reviews WHERE id = ?", arguments: [id.uuidString])
    }
  #endif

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
    try queue.write { db in
      let version = try Int.fetchOne(db, sql: "PRAGMA user_version") ?? 0
      #if DEBUG
        guard (0...4).contains(version) else {
          throw RepositoryError.incompatibleSchema
        }
      #else
        guard version == 0 || version == 1 else { throw RepositoryError.incompatibleSchema }
      #endif
      if version == 0 {
        // Never adopt an unrelated SQLite database as a new ledger.
        let existing =
          try Int.fetchOne(
            db,
            sql:
              "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'"
          ) ?? 0
        guard existing == 0 else { throw RepositoryError.incompatibleSchema }
        try db.execute(
          sql: """
            CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT NULL);
            CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB NOT NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0), time REAL NOT NULL, PRIMARY KEY(id, version));
            CREATE TABLE tombstones (id TEXT PRIMARY KEY NOT NULL);
            PRAGMA user_version = 1;
            """)
      }
      #if DEBUG
        if version == 0 || version == 1 {
          try Self.validateSyntheticSchema(db, version: 1)
          try db.execute(sql: Self.pendingReviewsDDL)
          try db.execute(sql: Self.pendingCandidatesDDL)
          try db.execute(sql: "PRAGMA user_version = 2")
        } else if version == 2 {
          try Self.validateSyntheticSchema(db, version: 2)
        } else {
          try Self.validateSyntheticSchema(db, version: version)
        }
        if version < 3 {
          try db.execute(sql: Self.manualReviewsDDL)
          if injectMigrationFailureAt == 1 { throw RepositoryError.storageFailure }
          try db.execute(sql: Self.ownedObservationsDDL)
          if injectMigrationFailureAt == 2 { throw RepositoryError.storageFailure }
          try db.execute(sql: Self.matchLinksDDL)
          if injectMigrationFailureAt == 3 { throw RepositoryError.storageFailure }
          try db.execute(sql: "PRAGMA user_version = 3")
          if injectMigrationFailureAt == 4 { throw RepositoryError.storageFailure }
        }
        if version < 4 {
          try db.execute(sql: Self.editorEntriesDDL)
          if injectMigrationFailureAt == 5 { throw RepositoryError.storageFailure }
          try db.execute(sql: "PRAGMA user_version = 4")
          if injectMigrationFailureAt == 6 { throw RepositoryError.storageFailure }
        }
      #endif
    }
  }

  func create(id: UUID, value: LedgerValue) throws {
    let data = try encode(value)
    let key = id.uuidString
    try queue.write { db in
      if try String.fetchOne(db, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
        != nil
      {
        throw RepositoryError.deleted
      }
      try db.execute(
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
    try queue.write { db in
      guard
        let row = try Row.fetchOne(
          db, sql: "SELECT version, value FROM records WHERE id = ?", arguments: [key])
      else {
        throw RepositoryError.missing
      }
      let old: Data = row["value"]
      let version: Int64 = row["version"]
      guard version == expectedVersion else { throw RepositoryError.conflict }
      let (next, overflow) = version.addingReportingOverflow(1)
      guard !overflow else { throw Spending.CalculationError.overflow }
      try db.execute(
        sql: "UPDATE records SET value = ?, version = ? WHERE id = ?", arguments: [data, next, key])
      try db.execute(
        sql: "INSERT INTO revisions VALUES (?, ?, ?, ?, ?, ?)",
        arguments: [key, next, old, data, origin, time.timeIntervalSince1970])
    }
  }

  func current(id: UUID) throws -> LedgerCurrent? {
    let row = try queue.read { db in
      try Row.fetchOne(
        db, sql: "SELECT version, value FROM records WHERE id = ?", arguments: [id.uuidString])
    }
    guard let row else { return nil }
    let data: Data = row["value"]
    let version: Int64 = row["version"]
    return LedgerCurrent(value: try decode(data), version: version)
  }

  func history(id: UUID) throws -> [LedgerRevision] {
    let rows = try queue.read { db in
      try Row.fetchAll(
        db,
        sql:
          "SELECT before_value, after_value, origin, time FROM revisions WHERE id = ? ORDER BY version",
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
    try queue.write { db in
      guard
        let currentVersion = try Int64.fetchOne(
          db, sql: "SELECT version FROM records WHERE id = ?", arguments: [key])
      else { throw RepositoryError.missing }
      guard currentVersion == expectedVersion else { throw RepositoryError.conflict }
      #if DEBUG
        // The pending input is independent; deleting one candidate only unlinks that candidate.
        try db.execute(
          sql: "DELETE FROM pending_candidates WHERE transaction_id = ?", arguments: [key])
      #endif
      try db.execute(sql: "INSERT INTO tombstones (id) VALUES (?)", arguments: [key])
      try db.execute(sql: "DELETE FROM records WHERE id = ?", arguments: [key])
      if removeHistory {
        try db.execute(sql: "DELETE FROM revisions WHERE id = ?", arguments: [key])
        #if DEBUG
          try db.execute(sql: "DELETE FROM editor_entries WHERE id = ?", arguments: [key])
          try db.execute(sql: "DELETE FROM owned_observations WHERE owner_id = ?", arguments: [key])
          try db.execute(
            sql: "DELETE FROM match_links WHERE owner_id = ? OR candidate_id = ?",
            arguments: [key, key])
        #endif
      }
    }
  }

  func eraseHistory(id: UUID, target: HistoryTarget) throws {
    let key = id.uuidString
    try queue.write { db in
      let current = try Int64.fetchOne(
        db, sql: "SELECT version FROM records WHERE id = ?", arguments: [key])
      let deleted =
        try String.fetchOne(db, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
        != nil
      guard current != nil || deleted else { throw RepositoryError.missing }
      switch target {
      case .active(let expected):
        guard current == expected else { throw RepositoryError.conflict }
      case .deleted:
        guard deleted && current == nil else { throw RepositoryError.conflict }
        #if DEBUG
          try db.execute(sql: "DELETE FROM owned_observations WHERE owner_id = ?", arguments: [key])
          try db.execute(
            sql: "DELETE FROM match_links WHERE owner_id = ? OR candidate_id = ?",
            arguments: [key, key])
        #endif
      }
      try db.execute(sql: "DELETE FROM revisions WHERE id = ?", arguments: [key])
      #if DEBUG
        try db.execute(
          sql: "DELETE FROM editor_entries WHERE id = ? AND version != ?",
          arguments: [key, current ?? -1])
      #endif
    }
  }

  func citationStatus(id: UUID, version: Int64) throws -> CitationStatus {
    let key = id.uuidString
    return try queue.read { db in
      guard version > 0 else { return .missing }
      if let current = try Int64.fetchOne(
        db, sql: "SELECT version FROM records WHERE id = ?", arguments: [key])
      {
        guard version <= current else { return .missing }
        if version == current { return .current }
        let retained = try Int64.fetchOne(
          db, sql: "SELECT version FROM revisions WHERE id = ? AND version = ?",
          arguments: [key, version + 1])
        return retained == nil ? .staleUnavailable : .staleRetained
      }
      guard
        try String.fetchOne(db, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
          != nil
      else { return .missing }
      let next = version == Int64.max ? version : version + 1
      let snapshot = try Int64.fetchOne(
        db,
        sql: "SELECT version FROM revisions WHERE id = ? AND (version = ? OR version = ?) LIMIT 1",
        arguments: [key, version, next])
      return snapshot == nil ? .deletedUnavailable : .deletedRetained
    }
  }

  func totals() throws -> [String: Int64] {
    let values = try queue.read { db in try Data.fetchAll(db, sql: "SELECT value FROM records") }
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

  private func encode(_ value: LedgerValue) throws -> Data {
    _ = try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode)
    guard value.minorUnits >= 0 else { throw RepositoryError.invalidAmount }
    guard value.occurredAt.timeIntervalSince1970.isFinite else { throw RepositoryError.invalidDate }
    return try JSONEncoder().encode(value)
  }

  private func decode(_ data: Data) throws -> LedgerValue {
    let value = try JSONDecoder().decode(LedgerValue.self, from: data)
    _ = try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode)
    guard value.minorUnits >= 0 else { throw RepositoryError.invalidAmount }
    guard value.occurredAt.timeIntervalSince1970.isFinite else { throw RepositoryError.invalidDate }
    return value
  }

  private func spendingMeaning(_ meaning: LedgerValue.Meaning) -> Spending.Meaning {
    switch meaning {
    case .expense: .expense
    case .income: .income
    case .internalTransfer: .internalTransfer
    case .refund: .refund
    case .unknown: .unknown
    }
  }

  #if DEBUG
    private static let pendingReviewsDDL =
      "CREATE TABLE pending_reviews (id TEXT PRIMARY KEY NOT NULL, origin TEXT NOT NULL CHECK (origin = 'automatic'), snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK ((namespace IS NULL AND event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT NULL)))"
    private static let pendingCandidatesDDL =
      "CREATE TABLE pending_candidates (review_id TEXT NOT NULL, transaction_id TEXT NOT NULL, version INTEGER NOT NULL CHECK (version > 0), PRIMARY KEY (review_id, transaction_id))"
    private static let manualReviewsDDL =
      "CREATE TABLE manual_reviews (id TEXT PRIMARY KEY NOT NULL, generation TEXT NOT NULL, snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK ((namespace IS NULL AND event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT NULL)))"
    private static let ownedObservationsDDL =
      "CREATE TABLE owned_observations (id TEXT PRIMARY KEY NOT NULL, owner_id TEXT NOT NULL, snapshot BLOB NOT NULL, namespace BLOB, event_id BLOB, CHECK ((namespace IS NULL AND event_id IS NULL) OR (namespace IS NOT NULL AND event_id IS NOT NULL)))"
    private static let matchLinksDDL =
      "CREATE TABLE match_links (owner_id TEXT NOT NULL, candidate_id TEXT NOT NULL, warning TEXT NOT NULL CHECK (warning = 'possibleDoubleCounting'), PRIMARY KEY (owner_id, candidate_id))"
    private static let editorEntriesDDL =
      "CREATE TABLE editor_entries (id TEXT NOT NULL, version INTEGER NOT NULL CHECK (version >= 0), payload BLOB NOT NULL, PRIMARY KEY (id, version))"

    private static func validateSyntheticSchema(_ db: Database, version: Int) throws {
      var expected = [
        "records":
          "CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, version INTEGER NOT NULL, value BLOB NOT NULL)",
        "revisions":
          "CREATE TABLE revisions (id TEXT NOT NULL, version INTEGER NOT NULL, before_value BLOB NOT NULL, after_value BLOB NOT NULL, origin TEXT NOT NULL CHECK(length(origin) > 0), time REAL NOT NULL, PRIMARY KEY(id, version))",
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
        db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")
      guard Set(names) == Set(expected.keys) else { throw RepositoryError.incompatibleSchema }
      let unexpected =
        try Int.fetchOne(
          db,
          sql:
            "SELECT COUNT(*) FROM sqlite_master WHERE type IN ('view', 'trigger') OR (type = 'index' AND sql IS NOT NULL)"
        ) ?? 0
      guard unexpected == 0 else { throw RepositoryError.incompatibleSchema }
      for (name, ddl) in expected {
        guard
          let actual = try String.fetchOne(
            db, sql: "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
            arguments: [name]),
          normalizedDDL(actual) == normalizedDDL(ddl)
        else { throw RepositoryError.incompatibleSchema }
      }
    }

    private static func normalizedDDL(_ sql: String) -> String {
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
  #endif
}

#if DEBUG
  extension LedgerRepository {
    struct EditorSnapshot {
      let drafts: [SyntheticManualEntry.DraftRecord]
      let records: [SyntheticManualEntry.Record]
    }

    func editorSnapshot() throws -> EditorSnapshot {
      try queue.read { db in
        let decoder = JSONDecoder()
        let draftRows = try Data.fetchAll(
          db,
          sql: "SELECT payload FROM editor_entries WHERE version = 0 ORDER BY rowid")
        let drafts = try draftRows.map {
          try decoder.decode(SyntheticManualEntry.DraftRecord.self, from: $0)
        }
        let rows = try Row.fetchAll(
          db,
          sql: """
            SELECT r.id, r.value, r.version, e.payload
            FROM records r JOIN editor_entries e ON r.id = e.id AND r.version = e.version
            ORDER BY r.rowid
            """)
        let records = try rows.map { row -> SyntheticManualEntry.Record in
          let key: String = row["id"]
          guard let id = UUID(uuidString: key) else { throw RepositoryError.incompatibleSchema }
          let payload: Data = row["payload"]
          let bytes: Data = row["value"]
          let version: Int64 = row["version"]
          let draft = try decoder.decode(SyntheticManualEntry.Draft.self, from: payload)
          let value = try decode(bytes)
          guard try draft.ledgerValue() == value else { throw RepositoryError.incompatibleSchema }
          let revisionRows = try Row.fetchAll(
            db,
            sql: """
              SELECT r.before_value, r.after_value, r.origin, r.time,
                     before.payload AS before_draft, after.payload AS after_draft
              FROM revisions r
              JOIN editor_entries before ON before.id = r.id AND before.version = r.version - 1
              JOIN editor_entries after ON after.id = r.id AND after.version = r.version
              WHERE r.id = ? ORDER BY r.version
              """, arguments: [key])
          let revisions = try revisionRows.map { revision -> SyntheticManualEntry.Revision in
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
          let links = try String.fetchAll(
            db,
            sql: "SELECT candidate_id FROM match_links WHERE owner_id = ? ORDER BY candidate_id",
            arguments: [key]
          ).compactMap(UUID.init(uuidString:))
          return .init(
            id: id, draft: draft, reviewed: try draft.reviewed(), value: value,
            version: version, revisions: revisions, possibleDuplicateOf: links)
        }
        return EditorSnapshot(drafts: drafts, records: records)
      }
    }

    func saveEditorDraft(_ draft: SyntheticManualEntry.DraftRecord, replacing: UUID?) throws {
      let bytes = try JSONEncoder().encode(draft)
      try queue.write { db in
        try Self.checkEditorDraft(draft.id, revision: replacing, db: db)
        try Self.checkPhotoOwnership(
          draft.draft.photoFingerprints, recordID: draft.id, completing: nil, db: db)
        try db.execute(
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
      return try queue.write { db in
        if let match = try Self.editorPhotoMatch(fingerprint, db: db) {
          let version: Int64 = match["version"]
          if version > 0 { return nil }
          let payload: Data = match["payload"]
          var saved = try JSONDecoder().decode(SyntheticManualEntry.DraftRecord.self, from: payload)
          if saved.shortcutReviewRequested != true {
            saved.shortcutReviewRequested = true
            try Self.updateEditorDraft(saved, db: db)
          }
          return saved.id
        }
        try db.execute(
          sql: "INSERT INTO editor_entries (id, version, payload) VALUES (?, 0, ?)",
          arguments: [draft.id.uuidString, bytes])
        return draft.id
      }
    }

    func takeEditorShortcutReview(id: UUID) throws -> SyntheticManualEntry.DraftRecord? {
      try queue.write { db in
        guard
          let payload = try Data.fetchOne(
            db, sql: "SELECT payload FROM editor_entries WHERE id = ? AND version = 0",
            arguments: [id.uuidString])
        else { return nil }
        var draft = try JSONDecoder().decode(SyntheticManualEntry.DraftRecord.self, from: payload)
        guard draft.shortcutReviewRequested == true else { return nil }
        draft.shortcutReviewRequested = nil
        try Self.updateEditorDraft(draft, db: db)
        return draft
      }
    }

    private static func updateEditorDraft(
      _ draft: SyntheticManualEntry.DraftRecord, db: Database
    ) throws {
      let payload = try JSONEncoder().encode(draft)
      try db.execute(
        sql: "UPDATE editor_entries SET payload = ? WHERE id = ? AND version = 0",
        arguments: [payload, draft.id.uuidString])
    }

    private static func checkPhotoOwnership(
      _ fingerprints: [String]?, recordID: UUID, completing: UUID?, db: Database
    ) throws {
      for fingerprint in fingerprints ?? [] {
        guard
          try editorPhotoMatch(fingerprint, except: recordID, completing: completing, db: db) == nil
        else { throw RepositoryError.photoAlreadyCaptured }
      }
    }

    private static func editorPhotoMatch(
      _ fingerprint: String, except: UUID? = nil, completing: UUID? = nil, db: Database
    ) throws -> Row? {
      // Fingerprints belong to active source provenance. Historical snapshots
      // and deletion tombstones do not claim a new import.
      try Row.fetchOne(
        db,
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
      try queue.write { db in
        try Self.checkEditorDraft(id, revision: revision, db: db)
        try db.execute(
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
      try queue.write { db in
        if let completing {
          try Self.checkEditorDraft(completing.id, revision: completing.revision, db: db)
        }
        try Self.checkPhotoOwnership(
          record.draft.photoFingerprints, recordID: record.id, completing: completing?.id, db: db)
        for match in matches {
          let version = try Int64.fetchOne(
            db,
            sql: "SELECT version FROM records WHERE id = ?", arguments: [match.id.uuidString])
          guard version == match.version else { throw RepositoryError.conflict }
        }
        if let replacing {
          guard
            let old = try Row.fetchOne(
              db,
              sql: "SELECT value FROM records WHERE id = ? AND version = ?",
              arguments: [key, replacing]),
            let revision = record.revisions.last
          else { throw RepositoryError.conflict }
          let before: Data = old["value"]
          try db.execute(
            sql: "UPDATE records SET value = ?, version = ? WHERE id = ?",
            arguments: [value, record.version, key])
          try db.execute(
            sql: "INSERT INTO revisions VALUES (?, ?, ?, ?, ?, ?)",
            arguments: [
              key, record.version, before, value, revision.origin,
              revision.time.timeIntervalSince1970,
            ])
        } else {
          guard
            try String.fetchOne(db, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key])
              == nil
          else { throw RepositoryError.deleted }
          try db.execute(
            sql: "INSERT INTO records (id, version, value) VALUES (?, 1, ?)",
            arguments: [key, value])
          for match in matches {
            try db.execute(
              sql: "INSERT INTO match_links VALUES (?, ?, 'possibleDoubleCounting')",
              arguments: [key, match.id.uuidString])
          }
        }
        try db.execute(
          sql: "INSERT INTO editor_entries VALUES (?, ?, ?)",
          arguments: [key, record.version, payload])
        if let completing {
          try db.execute(
            sql: "DELETE FROM editor_entries WHERE id = ? AND version = 0",
            arguments: [completing.id.uuidString])
        }
      }
    }

    private static func checkEditorDraft(_ id: UUID, revision: UUID?, db: Database) throws {
      let bytes = try Data.fetchOne(
        db,
        sql: "SELECT payload FROM editor_entries WHERE id = ? AND version = 0",
        arguments: [id.uuidString])
      let saved = try bytes.map {
        try JSONDecoder().decode(SyntheticManualEntry.DraftRecord.self, from: $0)
      }
      guard saved?.revision == revision else { throw RepositoryError.conflict }
    }
  }
#endif
