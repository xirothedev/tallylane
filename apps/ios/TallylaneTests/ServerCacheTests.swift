#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  final class ServerCacheTests: XCTestCase {
    func testServerCachePersistsTransactionsAccountChangesAndInvalidation() throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let first = try ServerCache(in: folder)
      let connection = try makeConnection()
      try first.saveConnections([connection])

      let transaction = try makeTransaction(
        id: "55555555-5555-4555-8555-555555555555",
        providerID: "sepay-2",
        reference: "REF-2",
        amount: "45000",
        receivedAt: 1_800_000_100
      )
      try first.replaceTransactions([transaction], nextCursor: "10")
      let secondTransaction = try makeTransaction(
        id: "66666666-6666-4666-8666-666666666666",
        providerID: "sepay-3",
        reference: nil,
        amount: "60000",
        receivedAt: 1_800_000_200
      )
      try first.appendTransactions([secondTransaction], nextCursor: "11")

      let work = try makeWorkRecord()
      let artifact = try makeArtifactRecord()
      try seedAccountRecords(first, work: work, artifact: artifact)
      try deleteArtifact(first, artifact: artifact)

      try assertReopenedCache(
        folder: folder,
        connection: connection,
        transactions: [transaction, secondTransaction],
        work: work
      )
      try assertStaleTombstoneAndInvalidation(folder: folder, work: work)
    }

    func testServerCacheMarksRowsStaleAndInvalidatesAll() throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let connection = try makeConnection()
      try cache.saveConnections([connection])
      let transaction = try makeTransaction(
        id: "55555555-5555-4555-8555-555555555555",
        providerID: "sepay-2",
        reference: "REF-2",
        amount: "45000",
        receivedAt: 1_800_000_100
      )
      try cache.replaceTransactions([transaction], nextCursor: "1")
      let work = try makeWorkRecord()
      try cache.saveAccountChanges([AccountDataChange(seq: "1", record: work)], cursor: "1")
      XCTAssertFalse(try cache.hasStaleRows())

      try cache.markSePayStale()
      try cache.markAccountRecordsStale()
      XCTAssertTrue(try cache.hasStaleRows())
      try cache.saveAccountChanges([], cursor: "1")
      XCTAssertFalse(try cache.hasStaleAccountRows())
      XCTAssertTrue(try cache.hasStaleSepayRows())

      let reopened = try ServerCache(in: folder)
      XCTAssertTrue(try reopened.hasStaleRows())
      try reopened.invalidateAll()
      XCTAssertEqual(try reopened.loadConnections(), [])
      XCTAssertEqual(try reopened.loadTransactions(), [])
      XCTAssertEqual(try reopened.loadAccountRecords(), [])
      XCTAssertNil(try reopened.transactionFeedCursor())
      XCTAssertNil(try reopened.accountFeedCursor())
      XCTAssertFalse(try reopened.hasStaleRows())
    }

    func testServerCacheTombstoneBlocksOlderLiveRevisionResurrection() throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let work = try makeWorkRecord()
      let tombstone = AccountDataRecord(
        id: work.id,
        kind: .work,
        revision: 2,
        payload: work.payload,
        createdAt: work.createdAt,
        updatedAt: Date(timeIntervalSince1970: 1_800_000_200),
        deletedAt: Date(timeIntervalSince1970: 1_800_000_200)
      )
      try cache.saveAccountChanges(
        [
          AccountDataChange(seq: "1", record: work),
          AccountDataChange(seq: "2", record: tombstone),
          AccountDataChange(seq: "3", record: work),
        ],
        cursor: "3"
      )
      XCTAssertTrue(try cache.loadAccountRecords(kind: .work).isEmpty)
      XCTAssertEqual(try cache.loadAccountTombstones()[.work]?[work.id], 2)
    }

    private func assertReopenedCache(
      folder: URL,
      connection: SepayConnection,
      transactions: [SepayTransaction],
      work: AccountDataRecord
    ) throws {
      let reopened = try ServerCache(in: folder)
      XCTAssertEqual(try reopened.loadConnections(), [connection])
      XCTAssertEqual(try reopened.loadTransactions(), transactions)
      XCTAssertEqual(try reopened.transactionFeedCursor(), "11")
      XCTAssertEqual(try reopened.accountFeedCursor(), "4")
      let active = try reopened.loadAccountRecords()
      XCTAssertEqual(active.map(\.id), [work.id])
      XCTAssertEqual(active.first?.revision, 2)
      XCTAssertEqual(try reopened.loadAccountRecords(kind: .artifact), [])
    }

    private func assertStaleTombstoneAndInvalidation(
      folder: URL,
      work: AccountDataRecord
    ) throws {
      let reopened = try ServerCache(in: folder)
      try saveStaleWorkTombstone(reopened, work: work)
      let afterStaleTombstone = try reopened.loadAccountRecords(kind: .work)
      XCTAssertEqual(afterStaleTombstone.map(\.id), [work.id])
      XCTAssertEqual(afterStaleTombstone.first?.revision, 2)

      try reopened.invalidateAccountData(kind: .work)
      XCTAssertEqual(try reopened.loadAccountRecords(kind: .work), [])
      XCTAssertNil(try reopened.accountFeedCursor())
    }

    private func makeConnection() throws -> SepayConnection {
      SepayConnection(
        id: try XCTUnwrap(UUID(uuidString: "44444444-4444-4444-8444-444444444444")),
        label: "MB Bank",
        status: .active,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        rotatedAt: nil,
        revokedAt: nil,
        lastWebhookAt: nil
      )
    }

    private func makeTransaction(
      id: String,
      providerID: String,
      reference: String?,
      amount: String,
      receivedAt: TimeInterval
    ) throws -> SepayTransaction {
      SepayTransaction(
        id: try XCTUnwrap(UUID(uuidString: id)),
        provider: "sepay",
        providerTransactionId: providerID,
        bankCode: reference == nil ? nil : "MB",
        accountNumber: reference == nil ? nil : "0123",
        subAccount: nil,
        referenceCode: reference,
        content: "Test",
        description: nil,
        direction: .outgoing,
        amountMinorUnits: amount,
        accumulatedMinorUnits: nil,
        currency: "VND",
        occurredAt: nil,
        possibleDuplicate: false,
        possibleDuplicateOfId: nil,
        receivedAt: Date(timeIntervalSince1970: receivedAt)
      )
    }

    private func makeWorkRecord() throws -> AccountDataRecord {
      AccountDataRecord(
        id: try XCTUnwrap(UUID(uuidString: "77777777-7777-4777-8777-777777777777")),
        kind: .work,
        revision: 1,
        payload: ["title": .string("Rent")],
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
        deletedAt: nil
      )
    }

    private func makeArtifactRecord() throws -> AccountDataRecord {
      AccountDataRecord(
        id: try XCTUnwrap(UUID(uuidString: "88888888-8888-4888-8888-888888888888")),
        kind: .artifact,
        revision: 1,
        payload: ["documentId": .string("doc-1")],
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
        deletedAt: nil
      )
    }

    private func seedAccountRecords(
      _ cache: ServerCache,
      work: AccountDataRecord,
      artifact: AccountDataRecord
    ) throws {
      let workUpdated = AccountDataRecord(
        id: work.id,
        kind: .work,
        revision: 2,
        payload: ["title": .string("Renamed")],
        createdAt: work.createdAt,
        updatedAt: Date(timeIntervalSince1970: 1_800_000_300),
        deletedAt: nil
      )
      try cache.saveAccountChanges(
        [
          AccountDataChange(seq: "1", record: work),
          AccountDataChange(seq: "2", record: workUpdated),
          AccountDataChange(seq: "3", record: artifact),
        ],
        cursor: "3"
      )
    }

    private func deleteArtifact(_ cache: ServerCache, artifact: AccountDataRecord) throws {
      let tombstone = AccountDataRecord(
        id: artifact.id,
        kind: .artifact,
        revision: 2,
        payload: artifact.payload,
        createdAt: artifact.createdAt,
        updatedAt: Date(timeIntervalSince1970: 1_800_000_400),
        deletedAt: Date(timeIntervalSince1970: 1_800_000_400)
      )
      try cache.saveAccountChanges(
        [AccountDataChange(seq: "4", record: tombstone)],
        cursor: "4"
      )
    }

    private func saveStaleWorkTombstone(
      _ cache: ServerCache,
      work: AccountDataRecord
    ) throws {
      let stale = AccountDataRecord(
        id: work.id,
        kind: .work,
        revision: 1,
        payload: work.payload,
        createdAt: work.createdAt,
        updatedAt: Date(timeIntervalSince1970: 1_800_000_500),
        deletedAt: Date(timeIntervalSince1970: 1_800_000_500)
      )
      try cache.saveAccountChanges(
        [AccountDataChange(seq: "5", record: stale)],
        cursor: "5"
      )
    }

    private func temporaryDirectory() -> URL {
      FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true)
    }
  }
#endif
