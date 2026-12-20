#if canImport(Tallylane)
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension LedgerRepositoryTests {
    #if !DEBUG
      func testReleaseRejectsRepositoryURLBeforeTouchingFiles() async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory
          .appendingPathComponent("ReleaseRepositoryGuard-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: root) }
        let existing = root.appendingPathComponent("existing.sqlite")
        let missing = root.appendingPathComponent("missing.sqlite")

        var connection: OpaquePointer?
        XCTAssertEqual(sqlite3_open(existing.path, &connection), SQLITE_OK)
        guard let connection = connection else {
          return XCTFail("Could not create synthetic fixture")
        }
        XCTAssertEqual(
          sqlite3_exec(
            connection,
            "CREATE TABLE sentinel (value TEXT); INSERT INTO sentinel VALUES ('fixture')",
            nil, nil, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_close(connection), SQLITE_OK)

        let original = try Data(contentsOf: existing)
        let namesBefore = try manager.contentsOfDirectory(atPath: root.path).sorted()
        for url in [existing, missing] {
          XCTAssertThrowsError(try LedgerRepository(url: url)) { error in
            XCTAssertEqual(error as? LedgerRepository.RepositoryError, .storageFailure)
          }
        }
        XCTAssertEqual(try Data(contentsOf: existing), original)
        XCTAssertFalse(manager.fileExists(atPath: missing.path))
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: root.path).sorted(), namesBefore)
      }

      func testReleaseRejectsSyntheticStorageWithoutTouchingExistingFiles() async throws {
        let root = FileManager.default.temporaryDirectory
          .appendingPathComponent("ReleaseSyntheticStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let marker = root.appendingPathComponent("synthetic-marker")
        let original = Data("synthetic".utf8)
        try original.write(to: marker)

        XCTAssertThrowsError(try LedgerStorage.applicationSupportRoot())
        XCTAssertThrowsError(try LedgerStorage.openSynthetic(in: root))
        XCTAssertEqual(try Data(contentsOf: marker), original)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(remaining, [marker.lastPathComponent])
      }
    #endif

    #if DEBUG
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
            "Protection metadata is unavailable; synthetic open failed closed before database "
              + "creation"
          )
        }
        try store.create(id: UUID(), value: sample(amount: 1))
        try assertProtectedSidecars(in: root)
      }

      private func assertProtectedSidecars(in root: URL) throws {
        let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
        let database = folder.appendingPathComponent("ledger.sqlite")
        XCTAssertEqual(
          try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup,
          false)
        var connection: OpaquePointer?
        XCTAssertEqual(sqlite3_open(database.path, &connection), SQLITE_OK)
        defer { sqlite3_close(connection) }
        XCTAssertEqual(
          sqlite3_exec(
            connection,
            "PRAGMA journal_mode=WAL; CREATE TABLE sidecar_fixture (value INTEGER); INSERT "
              + "INTO sidecar_fixture VALUES (1)",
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
        // The fixture table is intentionally outside the ledger schema. Confirm that
        // schema validation rejects it, then remove it while the WAL remains open.
        XCTAssertThrowsError(try LedgerRepository(url: database)) { error in
          guard case LedgerRepository.RepositoryError.incompatibleSchema = error else {
            return XCTFail("Unexpected error: \(error)")
          }
        }
        XCTAssertEqual(
          sqlite3_exec(connection, "DROP TABLE sidecar_fixture", nil, nil, nil), SQLITE_OK)
        _ = try LedgerStorage.openSynthetic(in: root)
      }
    #endif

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
  }
#endif
