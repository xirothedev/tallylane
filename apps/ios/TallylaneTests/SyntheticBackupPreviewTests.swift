#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylanePrototype

  final class SyntheticBackupPreviewTests: XCTestCase {
    func testPreviewDistinguishesDeletedUnknownConflictingAndLocalOnlyRecords() throws {
      let account = UUID()
      let same = UUID()
      let conflict = UUID()
      let deleted = UUID()
      let unknown = UUID()
      let localOnly = UUID()
      let items = try SyntheticBackupPreview.compare(
        localAccount: account, backupAccount: account,
        local: [
          .init(id: same, version: 1), .init(id: conflict, version: 2),
          .init(id: localOnly, version: 1),
        ],
        backup: [
          .init(id: same, version: 1), .init(id: conflict, version: 1),
          .init(id: deleted, version: 3), .init(id: unknown, version: 1),
        ], knownDeleted: [deleted])
      let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.kind) })
      XCTAssertEqual(byID[same], .sameVersionUnverified)
      XCTAssertEqual(byID[conflict], .conflictingVersions)
      XCTAssertEqual(byID[deleted], .backupMatchesKnownDeletion)
      XCTAssertEqual(byID[unknown], .backupOnlyUnknownHistory)
      XCTAssertEqual(byID[localOnly], .localOnly)
      XCTAssertEqual(items.map(\.id), items.map(\.id).sorted { $0.uuidString < $1.uuidString })
    }

    func testMismatchedAccountsDuplicateIDsAndInvalidVersionsFailClosed() {
      let account = UUID()
      let id = UUID()
      let record = SyntheticBackupPreview.Record(id: id, version: 1)
      XCTAssertThrowsError(
        try SyntheticBackupPreview.compare(
          localAccount: account, backupAccount: UUID(), local: [], backup: [], knownDeleted: [])
      ) { XCTAssertEqual($0 as? SyntheticBackupPreview.Error, .accountMismatch) }
      XCTAssertThrowsError(
        try SyntheticBackupPreview.compare(
          localAccount: account, backupAccount: account, local: [record, record], backup: [],
          knownDeleted: [])
      ) { XCTAssertEqual($0 as? SyntheticBackupPreview.Error, .duplicateID) }
      XCTAssertThrowsError(
        try SyntheticBackupPreview.compare(
          localAccount: account, backupAccount: account, local: [],
          backup: [.init(id: id, version: 0)], knownDeleted: [])
      ) { XCTAssertEqual($0 as? SyntheticBackupPreview.Error, .invalidVersion) }
      XCTAssertThrowsError(
        try SyntheticBackupPreview.compare(
          localAccount: account, backupAccount: account, local: [record], backup: [],
          knownDeleted: [id])
      ) { XCTAssertEqual($0 as? SyntheticBackupPreview.Error, .contradictoryDeletion) }
    }
  }
#endif
