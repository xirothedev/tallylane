#if canImport(Tallylane)
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension LedgerRepositoryTests {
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

    func testUpdateRejectsInvalidRevisionOriginWithoutMutatingRecord() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: sample(amount: 100))
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 300), origin: "   ",
          at: Date(timeIntervalSince1970: 1))
      ) { error in
        XCTAssertEqual(error as? LedgerRepository.RepositoryError, .invalidReview)
      }
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, sample(amount: 100))
      XCTAssertEqual(try reopened.current(id: id)?.version, 1)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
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

    func testRevisionInsertFailureRollsBackRecordAndReopens() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let id = UUID()
      let original = sample(amount: 100)
      let store = try LedgerRepository(url: url)
      try store.create(id: id, value: original)

      // Fault injection is confined to this new synthetic database. The trigger
      // fires at the revision insert, after the current-record update begins.
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      defer { if let connection { sqlite3_close(connection) } }
      guard let opened = connection else { return XCTFail("Could not open synthetic fixture") }
      let trigger = """
        CREATE TRIGGER synthetic_revision_abort BEFORE INSERT ON revisions
        BEGIN SELECT RAISE(ABORT, 'synthetic-revision-insert'); END
        """
      XCTAssertEqual(sqlite3_exec(opened, trigger, nil, nil, nil), SQLITE_OK)
      XCTAssertThrowsError(
        try store.update(
          id: id, expectedVersion: 1, value: sample(amount: 300), origin: "manual",
          at: Date(timeIntervalSince1970: 1))
      ) { error in
        XCTAssertTrue(String(describing: error).contains("synthetic-revision-insert"))
      }
      XCTAssertEqual(try store.current(id: id)?.value, original)
      XCTAssertEqual(try store.current(id: id)?.version, 1)
      XCTAssertTrue(try store.history(id: id).isEmpty)
      XCTAssertEqual(try store.totals(), ["VND": 100])

      XCTAssertEqual(
        sqlite3_exec(opened, "DROP TRIGGER synthetic_revision_abort", nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_close(opened), SQLITE_OK)
      connection = nil
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: id)?.value, original)
      XCTAssertEqual(try reopened.current(id: id)?.version, 1)
      XCTAssertTrue(try reopened.history(id: id).isEmpty)
      XCTAssertEqual(try reopened.totals(), ["VND": 100])
    }

    func testCorruptRecordPreventsPartialTotalsAfterReopen() async throws {
      let (url, directory) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: directory) }
      let validID = UUID()
      let corruptID = UUID()
      let store = try LedgerRepository(url: url)
      try store.create(id: validID, value: sample(amount: 100))
      try store.create(id: corruptID, value: sample(amount: 200))
      XCTAssertEqual(try store.totals(), ["VND": 300])

      // Corrupt only one record in the isolated synthetic database.
      var connection: OpaquePointer?
      XCTAssertEqual(sqlite3_open(url.path, &connection), SQLITE_OK)
      defer { if let connection { sqlite3_close(connection) } }
      guard let opened = connection else { return XCTFail("Could not open synthetic fixture") }
      let sql = "UPDATE records SET value = x'00' WHERE id = '\(corruptID.uuidString)'"
      XCTAssertEqual(sqlite3_exec(opened, sql, nil, nil, nil), SQLITE_OK)
      XCTAssertEqual(sqlite3_changes(opened), 1)
      XCTAssertEqual(sqlite3_close(opened), SQLITE_OK)
      connection = nil

      XCTAssertThrowsError(try store.totals())
      let reopened = try LedgerRepository(url: url)
      XCTAssertEqual(try reopened.current(id: validID)?.value, sample(amount: 100))
      XCTAssertThrowsError(try reopened.current(id: corruptID))
      XCTAssertThrowsError(try reopened.totals())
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

  }
#endif
