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

    private func temporaryDirectory() -> URL {
      FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true)
    }
  }
#endif
