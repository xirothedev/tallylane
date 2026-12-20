#if canImport(Tallylane) && DEBUG
  import Foundation
  import GRDB
  @testable import Tallylane
  import XCTest

  /// Exercises isolated synthetic database snapshots; this is not a system backup.
  @MainActor
  final class SyntheticBackupRecoveryTests: XCTestCase {
    func testLiveWALSnapshotRestoresRecordsRevisionsAndPendingReview() throws {
      let manager = FileManager.default
      let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try manager.createDirectory(at: root, withIntermediateDirectories: false)
      defer { try? manager.removeItem(at: root) }
      let sourceRoot = root.appendingPathComponent("source")
      let restoreRoot = root.appendingPathComponent("restored")
      try manager.createDirectory(at: sourceRoot, withIntermediateDirectories: false)
      try manager.createDirectory(at: restoreRoot, withIntermediateDirectories: false)

      let source = try openSyntheticForPlatform(in: sourceRoot)
      let sourceURL = sourceRoot.appendingPathComponent("TallylaneLedger/ledger.sqlite")
      let liveConnection = try DatabaseQueue(path: sourceURL.path)
      let mode = try liveConnection.writeWithoutTransaction { connection in
        let mode = try String.fetchOne(connection, sql: "PRAGMA journal_mode=WAL")
        try connection.execute(sql: "PRAGMA wal_autocheckpoint=0")
        return mode
      }
      XCTAssertEqual(mode, "wal")

      let id = UUID()
      let reviewID = UUID()
      try source.create(id: id, value: value(100))
      try source.update(
        id: id, expectedVersion: 1, value: value(200), origin: "manual",
        at: Date(timeIntervalSince1970: 5))
      let event = DuplicateReview.Event(origin: .manual, evidence: nil, interpretation: value(300))
      let candidate = try DuplicateReview.Candidate(id: id, version: 2, value: value(200))
      try source.stageSyntheticManualReview(id: reviewID, event: event, candidates: [candidate])

      let wal = URL(fileURLWithPath: sourceURL.path + "-wal")
      let walSize = try manager.attributesOfItem(atPath: wal.path)[.size] as? NSNumber
      XCTAssertGreaterThan(try XCTUnwrap(walSize).intValue, 32, "Expected a live WAL with frames")

      let snapshotURL = root.appendingPathComponent("snapshot.sqlite")
      do {
        let destination = try DatabaseQueue(path: snapshotURL.path)
        try liveConnection.backup(to: destination)
      }
      // Later source writes must not mutate the isolated snapshot.
      try source.update(
        id: id, expectedVersion: 2, value: value(400), origin: "manual",
        at: Date(timeIntervalSince1970: 6))
      XCTAssertEqual(try source.current(id: id)?.value, value(400))

      let folder = restoreRoot.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try manager.createDirectory(
        at: folder, withIntermediateDirectories: false,
        attributes: [.protectionKey: LedgerStorage.protection])
      let restoredURL = folder.appendingPathComponent("ledger.sqlite")
      try manager.copyItem(at: snapshotURL, to: restoredURL)
      try manager.setAttributes(
        [.protectionKey: LedgerStorage.protection], ofItemAtPath: restoredURL.path)
      let restored = try openSyntheticForPlatform(in: restoreRoot)
      try assertRestoredSnapshot(restored, id: id, reviewID: reviewID, database: restoredURL)
      withExtendedLifetime(liveConnection) {}
    }

    private func assertRestoredSnapshot(
      _ restored: LedgerRepository, id: UUID, reviewID: UUID, database: URL
    ) throws {
      XCTAssertEqual(try restored.current(id: id)?.value, value(200))
      XCTAssertEqual(try restored.current(id: id)?.version, 2)
      let revision = try XCTUnwrap(restored.history(id: id).first)
      XCTAssertEqual(revision.before, value(100))
      XCTAssertEqual(revision.after, value(200))
      XCTAssertEqual(revision.origin, "manual")
      XCTAssertEqual(try restored.totals(), ["VND": 200])
      let pending = try XCTUnwrap(restored.syntheticManualReview(id: reviewID))
      XCTAssertEqual(pending.interpretation, value(300))
      XCTAssertEqual(pending.candidateIDs, [id])
      XCTAssertEqual(pending.candidates.first?.version, 2)
      let integrity = try DatabaseQueue(path: database.path).read { connection in
        try String.fetchOne(connection, sql: "PRAGMA integrity_check")
      }
      XCTAssertEqual(integrity, "ok")
    }

    func testSnapshotAfterDeletionRetainsTombstoneAndDoesNotRecreateRecord() throws {
      let manager = FileManager.default
      let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try manager.createDirectory(at: root, withIntermediateDirectories: false)
      defer { try? manager.removeItem(at: root) }
      let sourceURL = root.appendingPathComponent("source.sqlite")
      let snapshotURL = root.appendingPathComponent("snapshot.sqlite")
      let source = try LedgerRepository(url: sourceURL)
      let deletedID = UUID()
      let retainedID = UUID()
      try source.create(id: deletedID, value: value(100))
      try source.create(id: retainedID, value: value(200))
      try source.delete(id: deletedID, expectedVersion: 1, removeHistory: true)

      do {
        let sourceConnection = try DatabaseQueue(path: sourceURL.path)
        let destination = try DatabaseQueue(path: snapshotURL.path)
        try sourceConnection.backup(to: destination)
      }

      let snapshot = try LedgerRepository(url: snapshotURL)
      XCTAssertNil(try snapshot.current(id: deletedID))
      XCTAssertEqual(try snapshot.citationStatus(id: deletedID, version: 1), .deletedUnavailable)
      XCTAssertEqual(try snapshot.totals(), ["VND": 200])
      XCTAssertThrowsError(try snapshot.create(id: deletedID, value: value(100))) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .deleted)
      }
      XCTAssertNil(try source.current(id: deletedID))
      XCTAssertEqual(try source.current(id: retainedID)?.value, value(200))
      XCTAssertEqual(try source.totals(), ["VND": 200])
    }

    func testCorruptRestoredDatabaseDoesNotChangeSourceOrOverwriteInput() throws {
      let manager = FileManager.default
      let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try manager.createDirectory(at: root, withIntermediateDirectories: false)
      defer { try? manager.removeItem(at: root) }
      let sourceRoot = root.appendingPathComponent("source")
      let restoreRoot = root.appendingPathComponent("restored")
      try manager.createDirectory(at: sourceRoot, withIntermediateDirectories: false)
      try manager.createDirectory(at: restoreRoot, withIntermediateDirectories: false)
      let source = try openSyntheticForPlatform(in: sourceRoot)
      let id = UUID()
      try source.create(id: id, value: value(100))

      let folder = restoreRoot.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try manager.createDirectory(
        at: folder, withIntermediateDirectories: false,
        attributes: [.protectionKey: LedgerStorage.protection])
      let broken = folder.appendingPathComponent("ledger.sqlite")
      let invalid = Data("not-a-synthetic-database".utf8)
      try invalid.write(to: broken)
      try manager.setAttributes(
        [.protectionKey: LedgerStorage.protection], ofItemAtPath: broken.path)
      XCTAssertThrowsError(try openSyntheticForPlatform(in: restoreRoot))
      XCTAssertEqual(try Data(contentsOf: broken), invalid)
      XCTAssertEqual(try source.current(id: id)?.value, value(100))
      XCTAssertEqual(try source.totals(), ["VND": 100])
    }

    private func openSyntheticForPlatform(in root: URL) throws -> LedgerRepository {
      #if targetEnvironment(simulator)
        // The simulator doesn't expose the file-protection metadata required by
        // LedgerStorage. This exercises repository recovery only; protected
        // storage needs separately authorized physical-device verification.
        let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }
        return try LedgerRepository(url: folder.appendingPathComponent("ledger.sqlite"))
      #else
        return try LedgerStorage.openSynthetic(in: root)
      #endif
    }

    private func value(_ amount: Int64) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: "VND", direction: .outflow,
        meaning: .expense, amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "account-synthetic", accountConfirmed: true,
        sourceID: "manual-synthetic", sourceConfirmed: true,
        occurredAt: Date(timeIntervalSince1970: 3))
    }
  }
#endif
