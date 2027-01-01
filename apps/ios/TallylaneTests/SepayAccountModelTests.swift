#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  @MainActor
  final class SepayAccountModelTests: XCTestCase {
    private let first = "11111111-1111-4111-8111-000000000001"
    private let second = "11111111-1111-4111-8111-000000000002"
    private var folder = FileManager.default.temporaryDirectory

    override func setUp() async throws {
      folder = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true)
    }

    override func tearDown() async throws {
      try? FileManager.default.removeItem(at: folder)
    }

    func testCancelledRequestKeepsRowsCurrent() async throws {
      let server = StubServer(pages: [[row(first)]])
      let cache = try ServerCache(in: folder)
      let model = server.model(cache: cache)
      await model.refresh()

      server.failure = { _ in CancellationError() }
      await model.refresh()

      XCTAssertNil(model.lastError)
      XCTAssertTrue(model.isComplete)
      XCTAssertFalse(try cache.hasStaleSepayRows())
    }

    func testTransportReportsCancellationInsteadOfAnUnavailableServer() async throws {
      let request = URLRequest(url: ServerAccountDataTestSupport.baseURL)
      let task = Task { try await URLSessionServerAPITransport().send(request) }
      task.cancel()
      do {
        _ = try await task.value
        XCTFail("expected cancellation")
      } catch {
        XCTAssertTrue(error is CancellationError)
      }
    }

    func testRefreshLoadsEveryPage() async throws {
      let server = StubServer(pages: [[row(first)], [row(second)]])
      let cache = try ServerCache(in: folder)
      let model = server.model(cache: cache)

      await model.refresh()

      XCTAssertEqual(ids(model.transactions), [first, second])
      XCTAssertEqual(ids(try cache.loadTransactions()), [first, second])
      XCTAssertTrue(model.isComplete)
    }

    func testFailedPageKeepsTheRowsAlreadyLoaded() async throws {
      let server = StubServer(pages: [[row(first)], [row(second)]])
      let model = server.model(cache: try ServerCache(in: folder))
      await model.refresh()

      server.failure = {
        $0.url?.query?.contains("cursor") == true ? ServerAPIError.unavailable : nil
      }
      await model.refresh()

      XCTAssertEqual(ids(model.transactions), [first, second])
      XCTAssertEqual(model.lastError, .unavailable)
      XCTAssertFalse(model.isComplete)
    }

    func testRefreshingConnectionsKeepsEveryTransactionPage() async throws {
      let server = StubServer(pages: [[row(first)], [row(second)]])
      let cache = try ServerCache(in: folder)
      let model = server.model(cache: cache)
      await model.refresh()

      await model.refreshConnections()

      XCTAssertNil(model.lastError)
      XCTAssertEqual(ids(model.transactions), [first, second])
      XCTAssertEqual(try cache.loadTransactions().count, 2)
      XCTAssertTrue(model.isComplete)
    }

    func testRecentFeedIsNotRequestedAgain() async throws {
      let server = StubServer(pages: [[row(first)]])
      let model = server.model(cache: try ServerCache(in: folder))
      await model.refreshIfNeeded()
      let requests = server.requestCount

      await model.refreshIfNeeded()

      XCTAssertEqual(server.requestCount, requests)
    }

    func testReviewConflictReloadsTheRowAndKeepsTotalsCurrent() async throws {
      let server = StubServer(pages: [[row(first), row(second)]])
      let cache = try ServerCache(in: folder)
      let model = server.model(cache: cache)
      await model.refresh()

      server.reviewStatus = [first: 200, second: 409]
      server.pages = [[row(first, revision: 1), row(second, decision: "income", revision: 3)]]
      let saved = await model.decide(
        .expense, for: [try uuid(first), try uuid(second)])

      XCTAssertFalse(saved)
      XCTAssertEqual(model.reviewError, .conflict)
      XCTAssertNil(model.lastError)
      XCTAssertTrue(model.isComplete)
      XCTAssertTrue(model.pendingReview.isEmpty)
      XCTAssertEqual(model.transactions.last?.review?.revision, 3)
      XCTAssertFalse(try cache.hasStaleSepayRows())
    }

    func testFailedReviewDoesNotMarkRowsStale() async throws {
      let server = StubServer(pages: [[row(first)]])
      let cache = try ServerCache(in: folder)
      let model = server.model(cache: cache)
      await model.refresh()

      server.reviewStatus = [first: 500]
      await model.decide(.expense, for: [try uuid(first)])

      XCTAssertEqual(model.reviewError, .failed)
      XCTAssertTrue(model.isComplete)
      XCTAssertEqual(model.pendingReview.count, 1)
      XCTAssertFalse(try cache.hasStaleSepayRows())
    }

    func testAnOlderPageDoesNotUndoASavedReview() async throws {
      let server = StubServer(pages: [[row(first)]])
      let model = server.model(cache: try ServerCache(in: folder))
      await model.refresh()
      server.reviewStatus = [first: 200]
      let saved = await model.decide(.expense, for: [try uuid(first)])
      XCTAssertTrue(saved)

      await model.refresh()

      XCTAssertEqual(model.transactions.first?.decision, .expense)
      XCTAssertTrue(model.pendingReview.isEmpty)
    }

    func testTimestampsMatchTheFormsTheServerAccepts() throws {
      let expected = Date(timeIntervalSince1970: 1_796_990_400)
      for raw in [
        "2026-12-11 19:00:00", "2026-12-11T19:00:00", "2026-12-11 19:00:00.250",
        "2026-12-11T12:00:00Z", "2026-12-11T12:00:00.250Z", "2026-12-11 19:00:00+07:00",
      ] {
        XCTAssertEqual(SepayTimestamp(raw).date, expected, raw)
      }
      XCTAssertNil(SepayTimestamp("yesterday").date)
      let encoded = try ServerJSON.encode([SepayTimestamp("2026-12-11 19:00:00")])
      XCTAssertEqual(String(bytes: encoded, encoding: .utf8), #"["2026-12-11 19:00:00"]"#)
    }

    func testAccountSyncReportsWhenItStopsAtThePageLimit() async throws {
      let cache = try ServerCache(in: folder)
      let transport = ServerAccountDataStubTransport { _ in
        let change = """
          {"seq":"1","record":{"id":"\(UUID().uuidString)","kind":"work","revision":1,\
          "payload":{},"createdAt":"2026-12-30T09:00:00.000Z",\
          "updatedAt":"2026-12-30T09:00:00.000Z","deletedAt":null}}
          """
        let changes = Array(repeating: change, count: 100).joined(separator: ",")
        return (200, Data("{\"changes\":[\(changes)],\"next\":\"7\"}".utf8))
      }
      let model = AccountDataSyncModel(
        client: AccountDataAPIClient(api: StubServer.api(transport)), cache: cache)

      await model.refresh()

      XCTAssertTrue(model.isIncomplete)
      XCTAssertNil(model.lastSyncedAt)
      XCTAssertTrue(try cache.hasStaleAccountRows())
    }

    private func ids(_ rows: [SepayTransaction]) -> [String] {
      rows.map { $0.id.uuidString.lowercased() }
    }

    private func uuid(_ text: String) throws -> UUID { try XCTUnwrap(UUID(uuidString: text)) }

    private func row(_ id: String, decision: String? = nil, revision: Int? = nil) -> String {
      StubServer.row(
        id, decision: decision ?? (revision == nil ? nil : "expense"), revision: revision)
    }
  }

  /// Serves fixed feed pages and answers reviews with a chosen status.
  private final class StubServer: ServerAPITransport, @unchecked Sendable {
    nonisolated(unsafe) var pages: [[String]]
    nonisolated(unsafe) var reviewStatus: [String: Int] = [:]
    nonisolated(unsafe) var failure: (URLRequest) -> (any Error)? = { _ in nil }
    nonisolated(unsafe) private(set) var requestCount = 0

    init(pages: [[String]]) { self.pages = pages }

    static func api(_ transport: any ServerAPITransport) -> ServerAPIClient {
      ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"), transport: transport)
    }

    static func row(_ id: String, decision: String?, revision: Int?) -> String {
      let review =
        if let decision, let revision {
          """
          {"decision":"\(decision)","revision":\(revision),\
          "reviewedAt":"2026-12-30T10:00:00.000Z"}
          """
        } else {
          "null"
        }
      return """
        {"id":"\(id)","provider":"sepay","providerTransactionId":"\(id)","bankCode":"MB",\
        "accountNumber":"0123","subAccount":null,"referenceCode":null,"content":"Rent",\
        "description":null,"direction":"out","amountMinorUnits":"100000",\
        "accumulatedMinorUnits":null,"currency":"VND","occurredAt":"2026-12-30 09:00:00",\
        "possibleDuplicate":false,"possibleDuplicateOfId":null,\
        "receivedAt":"2026-12-30T10:00:00.000Z","review":\(review)}
        """
    }

    @MainActor func model(cache: ServerCache) -> SepayAccountModel {
      SepayAccountModel(client: SepayAPIClient(api: Self.api(self)), cache: cache)
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      requestCount += 1
      if let error = failure(request) { throw error }
      let url = try XCTUnwrap(request.url)
      let (status, body) = answer(url)
      let response = try XCTUnwrap(
        HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
      return (Data(body.utf8), response)
    }

    private func answer(_ url: URL) -> (Int, String) {
      if url.path.hasSuffix("/connections") { return (200, #"{"connections":[]}"#) }
      if url.path.hasSuffix("/review") {
        let id = url.pathComponents.dropLast().last ?? ""
        return (reviewStatus[id] ?? 404, Self.row(id, decision: "expense", revision: 1))
      }
      let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
      let index = query?.first { $0.name == "cursor" }?.value.flatMap(Int.init) ?? 0
      let next = index + 1 < pages.count ? "\"\(index + 1)\"" : "null"
      return (200, "{\"items\":[\(pages[index].joined(separator: ","))],\"next\":\(next)}")
    }
  }
#endif
