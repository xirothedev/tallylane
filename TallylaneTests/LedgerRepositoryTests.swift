#if canImport(Tallylane)
  import Foundation
  import SQLite3
  import XCTest
  @testable import Tallylane

  @MainActor
  final class LedgerRepositoryTests: XCTestCase {
    func testCreateEditAndReopenKeepsOnlyCurrentSpendingAndHistory() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let original = sample(amount: 100)
      let edited = sample(amount: 250)
      do {
        let store = try LedgerRepository(url: url)
        try store.create(id: id, value: original)
        try store.update(
          id: id, expectedVersion: 1, value: edited, origin: "manual",
          at: Date(timeIntervalSince1970: 10))
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, edited)
      XCTAssertEqual(try reopened.totals(), ["VND": 250])
      let revision = try XCTUnwrap(reopened.history(id: id).first)
      XCTAssertEqual(revision.before, original)
      XCTAssertEqual(revision.after, edited)
      XCTAssertEqual(revision.origin, "manual")
      XCTAssertEqual(revision.time, Date(timeIntervalSince1970: 10))
    }

    func testFailedRevisionInsertRollsBackCurrentValue() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 100))
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 300), origin: "",
          at: Date(timeIntervalSince1970: 1)))
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, sample(amount: 100))
      XCTAssertEqual(try reopened.current(id: id)?.version, 1)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
    }

    func testDeleteAndCitationVersions() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      let retained = UUID()
      let erased = UUID()
      for id in [retained, erased] {
        try store.create(id: id, value: sample(amount: 1))
        XCTAssertEqual(try store.citationStatus(id: id, version: 1), .current)
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
          at: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleRetained)
        XCTAssertEqual(try store.citationStatus(id: id, version: 3), .missing)
      }
      try store.delete(id: retained, expectedVersion: 2, removeHistory: false)
      try store.delete(id: erased, expectedVersion: 2, removeHistory: true)
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: 1), .deletedRetained)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: 2), .deletedRetained)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: .max), .deletedUnavailable)
      XCTAssertEqual(try reopened.citationStatus(id: erased, version: 2), .deletedUnavailable)
      XCTAssertEqual(try reopened.citationStatus(id: UUID(), version: 1), .missing)
      XCTAssertEqual(try reopened.history(id: retained).count, 1)
      XCTAssertTrue(try reopened.history(id: erased).isEmpty)
      try reopened.eraseHistory(id: retained, target: .deleted)
      XCTAssertTrue(try LedgerRepository(url: url).history(id: retained).isEmpty)
      XCTAssertEqual(try reopened.citationStatus(id: retained, version: 1), .deletedUnavailable)
      XCTAssertNil(try reopened.current(id: retained))
      XCTAssertThrowsError(try reopened.create(id: erased, value: sample(amount: 1)))
    }

    func testIndependentStaleWriterCannotReplaceNewerDataOrHistory() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let first = try LedgerRepository(url: url)
      let second = try LedgerRepository(url: url)
      let id = UUID()
      try first.create(id: id, value: sample(amount: 10))
      let firstVersion = try XCTUnwrap(first.current(id: id)?.version)
      let secondVersion = try XCTUnwrap(second.current(id: id)?.version)
      try first.update(
        id: id, expectedVersion: firstVersion, value: sample(amount: 20), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertThrowsError(
        try second.update(
          id: id, expectedVersion: secondVersion, value: sample(amount: 30), origin: "manual",
          at: Date(timeIntervalSince1970: 2))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertThrowsError(
        try second.delete(id: id, expectedVersion: secondVersion, removeHistory: true)
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, sample(amount: 20))
      XCTAssertEqual(try reopened.current(id: id)?.version, 2)
      XCTAssertEqual(try reopened.history(id: id).count, 1)
      XCTAssertEqual(try reopened.totals(), ["VND": 20])
    }

    func testVersionOverflowDoesNotChangeValueOrAppendRevision() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 10))
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(db, "UPDATE records SET version = 9223372036854775807", nil, nil, nil),
        SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: .max, value: sample(amount: 99), origin: "manual",
          at: Date(timeIntervalSince1970: 1))
      ) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
      XCTAssertEqual(try store.current(id: id)?.value, sample(amount: 10))
      XCTAssertEqual(try store.current(id: id)?.version, .max)
      XCTAssertTrue(try store.history(id: id).isEmpty)
    }

    func testErasedHistoricalCitationDoesNotImplySnapshotExists() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 1))
      try store.update(
        id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleRetained)
      try store.eraseHistory(id: id, target: .active(expectedVersion: 2))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleUnavailable)
      XCTAssertEqual(try store.citationStatus(id: id, version: 2), .current)
      XCTAssertEqual(try store.citationStatus(id: id, version: 0), .missing)
      XCTAssertTrue(try store.history(id: id).isEmpty)
      try store.update(
        id: id, expectedVersion: 2, value: sample(amount: 3), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertEqual(try store.citationStatus(id: id, version: 1), .staleUnavailable)
      XCTAssertEqual(try store.citationStatus(id: id, version: 2), .staleRetained)
    }

    func testHistoryErasureRejectsStaleActiveAndDeletedTargets() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let first = try LedgerRepository(url: url)
      let second = try LedgerRepository(url: url)
      let id = UUID()
      try first.create(id: id, value: sample(amount: 1))
      try first.update(
        id: id, expectedVersion: 1, value: sample(amount: 2), origin: "manual",
        at: Date(timeIntervalSince1970: 1))
      let oldVersion = try XCTUnwrap(second.current(id: id)?.version)
      try first.update(
        id: id, expectedVersion: 2, value: sample(amount: 3), origin: "manual",
        at: Date(timeIntervalSince1970: 2))
      XCTAssertThrowsError(
        try second.eraseHistory(id: id, target: .active(expectedVersion: oldVersion))
      ) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertThrowsError(try second.eraseHistory(id: id, target: .deleted)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try first.history(id: id).count, 2)
      try first.delete(id: id, expectedVersion: 3, removeHistory: false)
      XCTAssertThrowsError(try second.eraseHistory(id: id, target: .active(expectedVersion: 3))) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .conflict)
      }
      XCTAssertEqual(try first.history(id: id).count, 2)
      try second.eraseHistory(id: id, target: .deleted)
      XCTAssertTrue(try first.history(id: id).isEmpty)
    }

    func testDistinctIdenticalAndPartialEntriesAndOverflow() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = try LedgerRepository(url: url)
      try store.create(id: UUID(), value: sample(amount: 10))
      try store.create(id: UUID(), value: sample(amount: 10))
      try store.create(id: UUID(), value: sample(amount: 5, code: "USD"))
      try store.create(id: UUID(), value: sample(amount: 20, confirmed: false))
      try store.create(id: UUID(), value: sample(amount: 50, meaning: .internalTransfer))
      XCTAssertEqual(try store.totals(), ["VND": 20, "USD": 5])
      try store.create(id: UUID(), value: sample(amount: .max))
      XCTAssertThrowsError(try store.totals()) {
        XCTAssertEqual($0 as? Spending.CalculationError, .overflow)
      }
      XCTAssertThrowsError(try store.create(id: UUID(), value: sample(amount: -1)))
      XCTAssertThrowsError(try store.create(id: UUID(), value: sample(amount: 1, code: "ZZZ")))
    }

    func testFutureSchemaIsRejectedWithoutDestroyingData() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
      XCTAssertEqual(
        sqlite3_exec(
          db,
          "CREATE TABLE sentinel (value TEXT); INSERT INTO sentinel VALUES ('synthetic'); PRAGMA user_version = 42",
          nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
      XCTAssertThrowsError(try LedgerRepository(url: url))
      db = nil
      XCTAssertEqual(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
      var statement: OpaquePointer?
      XCTAssertEqual(
        sqlite3_prepare_v2(db, "SELECT value FROM sentinel", -1, &statement, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
      XCTAssertEqual(String(cString: try XCTUnwrap(sqlite3_column_text(statement, 0))), "synthetic")
      sqlite3_finalize(statement)
      sqlite3_close(db)
    }

    func testSyntheticProtectedDirectoryAndSQLiteSidecarsHaveProtectionMetadata() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let store: LedgerRepository
      do {
        store = try LedgerStorage.openSynthetic(in: root)
      } catch {
        let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
        let attributes = try FileManager.default.attributesOfItem(atPath: folder.path)
        guard attributes[.protectionKey] == nil else { throw error }
        XCTAssertFalse(
          FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("ledger.sqlite").path))
        throw XCTSkip(
          "Protection metadata is unavailable; synthetic open failed closed before database creation"
        )
      }
      try store.create(id: UUID(), value: sample(amount: 1))
      let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
      let database = folder.appendingPathComponent("ledger.sqlite")
      XCTAssertEqual(
        try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, false)
      var db: OpaquePointer?
      XCTAssertEqual(sqlite3_open(database.path, &db), SQLITE_OK)
      defer { sqlite3_close(db) }
      XCTAssertEqual(
        sqlite3_exec(
          db,
          "PRAGMA journal_mode=WAL; CREATE TABLE sidecar_fixture (value INTEGER); INSERT INTO sidecar_fixture VALUES (1)",
          nil, nil, nil), SQLITE_OK)
      for url in [
        folder, database, URL(fileURLWithPath: database.path + "-wal"),
        URL(fileURLWithPath: database.path + "-shm"),
      ] {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        XCTAssertEqual(
          attributes[.protectionKey] as? String,
          FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
        XCTAssertEqual(
          try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, false)
      }
      _ = try LedgerStorage.openSynthetic(in: root)
    }

    func testProtectedOpenRejectsPreexistingUnprotectedDirectoryWithoutReplacingData() async throws
    {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: false,
        attributes: [.protectionKey: FileProtectionType.none])
      let marker = folder.appendingPathComponent("synthetic-marker")
      try Data("synthetic".utf8).write(to: marker)
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
      XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "synthetic")
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("ledger.sqlite").path))
    }

    func testStorageSelectsFirstDeviceUnlockProtection() async {
      XCTAssertEqual(LedgerStorage.protection, .completeUntilFirstUserAuthentication)
    }

    func testOldProtectionAndExistingDatabaseSidecarsAreNotChanged() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try FileManager.default.createDirectory(
        at: folder, withIntermediateDirectories: false,
        attributes: [.protectionKey: FileProtectionType.complete])
      for name in [
        "ledger.sqlite", "ledger.sqlite-wal", "ledger.sqlite-shm", "ledger.sqlite-journal",
      ] {
        try Data("synthetic-\(name)".utf8).write(to: folder.appendingPathComponent(name))
      }
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
      for name in [
        "ledger.sqlite", "ledger.sqlite-wal", "ledger.sqlite-shm", "ledger.sqlite-journal",
      ] {
        XCTAssertEqual(
          try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8),
          "synthetic-\(name)")
      }
    }

    func testProtectedOpenRejectsSymlinkWithoutTouchingTarget() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let target = root.appendingPathComponent("target", isDirectory: true)
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
      let marker = target.appendingPathComponent("synthetic-marker")
      try Data("synthetic".utf8).write(to: marker)
      try FileManager.default.createSymbolicLink(
        at: root.appendingPathComponent("TallylaneLedger"), withDestinationURL: target)
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
      XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "synthetic")
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: target.appendingPathComponent("ledger.sqlite").path))
    }

    func testProtectedOpenRejectsSymlinkRoot() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let target = root.appendingPathComponent("target", isDirectory: true)
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
      let link = root.appendingPathComponent("link")
      try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
      XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: link))
      XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    func testProtectedOpenRejectsMissingRoot() async throws {
      let (_, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      XCTAssertThrowsError(
        try LedgerStorage.openSynthetic(in: root.appendingPathComponent("missing")))
      XCTAssertFalse(
        FileManager.default.fileExists(atPath: root.appendingPathComponent("missing").path))
    }

    private func sample(
      amount: Int64, code: String = "VND", confirmed: Bool = true,
      meaning: LedgerValue.Meaning = .expense
    ) -> LedgerValue {
      LedgerValue(
        minorUnits: amount, currencyCode: code, direction: .outflow,
        meaning: meaning, amountConfirmed: confirmed, directionConfirmed: true,
        meaningConfirmed: true, category: nil, categoryConfirmed: false,
        accountID: "account-synthetic", accountConfirmed: true,
        sourceID: "manual-synthetic", sourceConfirmed: true,
        occurredAt: Date(timeIntervalSince1970: 3))
    }

    private func temporaryStore() throws -> (URL, URL) {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      return (directory.appendingPathComponent("ledger.sqlite"), directory)
    }
  }
#endif
