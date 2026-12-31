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
      XCTAssertFalse(model.isShowingStaleCache)

      transport.failing = true
      let offline = SepayAccountModel(client: SepayAPIClient(api: api), cache: cache)
      offline.loadCache()
      XCTAssertEqual(offline.transactions.count, 1)
      await offline.refresh()
      XCTAssertEqual(offline.lastError, .unavailable)
      XCTAssertTrue(offline.isShowingStaleCache)
      XCTAssertEqual(offline.transactions.count, 1)
      XCTAssertTrue(try cache.hasStaleRows())

      let reopened = SepayAccountModel(client: SepayAPIClient(api: api), cache: cache)
      reopened.loadCache()
      XCTAssertTrue(reopened.isShowingStaleCache)
      transport.failing = false
      await reopened.refresh()
      XCTAssertNil(reopened.lastError)
      XCTAssertFalse(reopened.isShowingStaleCache)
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
      XCTAssertTrue(reopened.isShowingStaleCache)
      await reopened.refresh()
      XCTAssertNil(reopened.lastError)
      XCTAssertFalse(reopened.isShowingStaleCache)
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

    @MainActor
    func testAccountDataSyncModelInvalidationReportsUnavailableCache() {
      let model = AccountDataSyncModel()
      model.invalidateServerCache()
      XCTAssertEqual(model.lastError, .failed)
      model.invalidate()
      XCTAssertEqual(model.lastError, .failed)
    }

    @MainActor
    func testAccountDataSyncModelUnconfiguredRefreshPersistsStaleMarker() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let server = FeedServer()
      let api = ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"),
        transport: FeedTransport(server: server)
      )
      let seeded = AccountDataSyncModel(client: AccountDataAPIClient(api: api), cache: cache)
      await seeded.refresh()
      XCTAssertFalse(try cache.hasStaleAccountRows())

      let offline = AccountDataSyncModel(client: nil, cache: cache)
      offline.loadCache()
      XCTAssertFalse(offline.isShowingStaleCache)
      await offline.refresh()
      XCTAssertEqual(offline.lastError, .notConfigured)
      XCTAssertTrue(offline.isShowingStaleCache)
      XCTAssertTrue(try cache.hasStaleAccountRows())
    }

    @MainActor
    func testSepayConnectionCommitKeepsStaleTransactionMarker() async throws {
      let folder = temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: folder) }
      let cache = try ServerCache(in: folder)
      let seeder = SepayAccountModel(
        client: SepayAPIClient(
          api: ServerAPIClient(
            baseURL: ServerAccountDataTestSupport.baseURL,
            tokens: ServerAccountDataStaticTokens("test-token"),
            transport: ToggleServerTransport()
          )
        ),
        cache: cache
      )
      await seeder.refresh()
      try cache.markSePayStale()
      try cache.saveConnections(try cache.loadConnections())

      let credentialsJSON = """
        {"connection":{"id":"33333333-3333-4333-8333-333333333333",\
        "label":"New","status":"active","createdAt":"2026-12-30T10:05:00.000Z",\
        "rotatedAt":null,"revokedAt":null,"lastWebhookAt":null},\
        "webhookUrl":"https://hooks.example.invalid/sepay/token","apiKey":"secret"}
        """
      let transport = ServerAccountDataStubTransport { _ in
        (201, Data(credentialsJSON.utf8))
      }
      let model = SepayAccountModel(
        client: SepayAPIClient(
          api: ServerAPIClient(
            baseURL: ServerAccountDataTestSupport.baseURL,
            tokens: ServerAccountDataStaticTokens("test-token"),
            transport: transport
          )
        ),
        cache: cache
      )
      model.loadCache()
      XCTAssertTrue(model.isShowingStaleCache)
      await model.createConnection(label: "New")
      XCTAssertNil(model.lastError)
      XCTAssertNotNil(model.credentials)
      XCTAssertTrue(model.isShowingStaleCache)
      XCTAssertTrue(try cache.hasStaleSepayRows())
    }

    private func temporaryDirectory() -> URL {
      FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true)
    }
  }
#endif
