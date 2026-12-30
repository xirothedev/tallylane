#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  final class ServerAccountDataModelTests: XCTestCase {
    @MainActor
    func testSepayAccountModelCachesRefreshAndMarksStaleOnNetworkFailure() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let transport = ToggleServerTransport()
      let api = ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"),
        transport: transport
      )
      let model = SepayAccountModel(client: SepayAPIClient(api: api), cache: cache)
      await model.refresh()

      XCTAssertNil(model.lastError)
      XCTAssertEqual(model.connections.count, 1)
      XCTAssertEqual(model.transactions.count, 1)
      XCTAssertFalse(model.usingCachedData)

      transport.failing = true
      let offline = SepayAccountModel(client: SepayAPIClient(api: api), cache: cache)
      offline.loadCache()
      XCTAssertEqual(offline.transactions.count, 1)
      await offline.refresh()
      XCTAssertEqual(offline.lastError, .unavailable)
      XCTAssertTrue(offline.usingCachedData)
      XCTAssertEqual(offline.transactions.count, 1)
      XCTAssertTrue(try cache.hasStaleRows())

      let reopened = SepayAccountModel(client: SepayAPIClient(api: api), cache: cache)
      reopened.loadCache()
      XCTAssertTrue(reopened.usingCachedData)
      transport.failing = false
      await reopened.refresh()
      XCTAssertNil(reopened.lastError)
      XCTAssertFalse(reopened.usingCachedData)
      XCTAssertFalse(try cache.hasStaleRows())
    }

    @MainActor
    func testAccountDataSyncModelAppliesChangeFeedAndInvalidation() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let server = FeedServer()
      let transport = FeedTransport(server: server)
      let api = ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"),
        transport: transport
      )
      let model = AccountDataSyncModel(client: AccountDataAPIClient(api: api), cache: cache)
      await model.refresh()
      XCTAssertEqual(model.records(for: .work).first?.revision, 1)
      XCTAssertEqual(model.records(for: .artifact).count, 1)
      XCTAssertEqual(try cache.accountFeedCursor(), "2")

      server.appendReviseWorkAndDeleteArtifact()
      await model.refresh()
      XCTAssertEqual(model.records(for: .work).first?.revision, 2)
      XCTAssertEqual(model.records(for: .work).first?.payload["title"], .string("Renamed"))
      XCTAssertTrue(model.records(for: .artifact).isEmpty)
      XCTAssertEqual(try cache.accountFeedCursor(), "4")

      model.invalidate()
      for records in model.recordsByKind.values {
        XCTAssertTrue(records.isEmpty)
      }
      XCTAssertNil(try cache.accountFeedCursor())
      XCTAssertTrue(try cache.loadAccountRecords().isEmpty)
    }

    @MainActor
    func testAccountDataSyncModelIgnoresOlderRevisionsDuringReplay() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let server = FeedServer()
      let model = AccountDataSyncModel(
        client: AccountDataAPIClient(
          api: ServerAPIClient(
            baseURL: ServerAccountDataTestSupport.baseURL,
            tokens: ServerAccountDataStaticTokens("test-token"),
            transport: FeedTransport(server: server)
          )
        ),
        cache: cache
      )
      await model.refresh()
      server.appendNewerThenOlderWorkRevisions()
      await model.refresh()
      let work = try XCTUnwrap(model.records(for: .work).first)
      XCTAssertEqual(work.revision, 2)
      XCTAssertEqual(work.payload["title"], .string("Renamed"))
      XCTAssertEqual(try cache.accountFeedCursor(), "4")
    }

    @MainActor
    func testAccountDataSyncModelIgnoresOlderRevisionAfterTombstone() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let server = FeedServer()
      let model = AccountDataSyncModel(
        client: AccountDataAPIClient(
          api: ServerAPIClient(
            baseURL: ServerAccountDataTestSupport.baseURL,
            tokens: ServerAccountDataStaticTokens("test-token"),
            transport: FeedTransport(server: server)
          )
        ),
        cache: cache
      )
      await model.refresh()
      server.appendTombstoneThenOlderWorkRevision()
      await model.refresh()
      XCTAssertTrue(model.records(for: .work).isEmpty)
      XCTAssertTrue(try cache.loadAccountRecords(kind: .work).isEmpty)
      XCTAssertEqual(try cache.loadAccountTombstones()[.work]?[server.workID], 2)
      XCTAssertEqual(try cache.accountFeedCursor(), "4")
    }

    @MainActor
    func testAccountDataSyncModelRestoresPersistedStaleMarkerAndClearsItOnSuccess() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let server = FeedServer()
      let api = ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"),
        transport: FeedTransport(server: server)
      )
      let first = AccountDataSyncModel(client: AccountDataAPIClient(api: api), cache: cache)
      await first.refresh()
      try cache.markAccountRecordsStale()

      let reopened = AccountDataSyncModel(client: AccountDataAPIClient(api: api), cache: cache)
      reopened.loadCache()
      XCTAssertTrue(reopened.usingCachedData)
      await reopened.refresh()
      XCTAssertNil(reopened.lastError)
      XCTAssertFalse(reopened.usingCachedData)
      XCTAssertFalse(try cache.hasStaleAccountRows())
    }

    @MainActor
    func testAccountDataSyncModelPersistsCursorForEmptyAccount() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let model = AccountDataSyncModel(
        client: AccountDataAPIClient(
          api: ServerAPIClient(
            baseURL: ServerAccountDataTestSupport.baseURL,
            tokens: ServerAccountDataStaticTokens("test-token"),
            transport: FeedTransport(server: FeedServer(empty: true))
          )
        ),
        cache: cache
      )
      await model.refresh()
      XCTAssertNil(model.lastError)
      XCTAssertEqual(try cache.accountFeedCursor(), "0")
      XCTAssertNotNil(try cache.accountSyncDate())
    }

    private func temporaryDirectory() -> URL {
      FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true)
    }
  }
#endif
