#if canImport(Tallylane) && DEBUG
  import Foundation
  import SQLite3
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticDecisionTests {
    func testV2UpgradePreservesPendingRecordsHistoryAndCitation() async throws {
      let (url, root) = try temporaryStore()
      defer { try? FileManager.default.removeItem(at: root) }
      let fixture = try createV2Fixture(url)
      let active = fixture.active
      let deleted = fixture.deleted
      let review = fixture.review
      let store = try LedgerRepository(url: url)
      XCTAssertEqual(try store.current(id: active)?.value, value(200))
      XCTAssertEqual(try store.history(id: active).first?.before, value(100))
      XCTAssertEqual(try store.citationStatus(id: deleted, version: 1), .deletedRetained)
      XCTAssertEqual(try store.syntheticReview(id: review)?.candidateIDs, [active])
      XCTAssertEqual(try store.syntheticReview(id: review)?.interpretation, value(100))
      XCTAssertEqual(try LedgerRepository(url: url).current(id: active)?.version, 2)
      XCTAssertEqual(try schemaVersion(url), 4)
    }

    func testInjectedV3MigrationFailureLeavesV2Unchanged() async throws {
      for step in 1...4 {
        let (url, root) = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try createV2Fixture(url)
        let active = fixture.active
        let review = fixture.review
        XCTAssertThrowsError(try LedgerRepository(syntheticMigrationFailureURL: url, atStep: step))
        XCTAssertEqual(try schemaVersion(url), 2)
        var connection: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(url.path, &connection, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        var statement: OpaquePointer?
        XCTAssertEqual(
          sqlite3_prepare_v2(
            connection,
            "SELECT COUNT(*) FROM sqlite_master WHERE name IN ('manual_reviews', "
              + "'owned_observations', 'match_links')",
            -1, &statement, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
        XCTAssertEqual(sqlite3_column_int(statement, 0), 0)
        sqlite3_finalize(statement)
        sqlite3_close(connection)
        let reopened = try LedgerRepository(url: url)
        XCTAssertEqual(try reopened.syntheticReview(id: review)?.candidateIDs, [active])
        XCTAssertEqual(try reopened.current(id: active)?.value, value(200))
      }
    }

  }
#endif
