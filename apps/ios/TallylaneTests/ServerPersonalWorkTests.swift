#if canImport(Tallylane)
  import TallylanePrototype
  import XCTest

  @testable import Tallylane

  @MainActor final class ServerPersonalWorkTests: XCTestCase {
    func testWorkAndAttachmentsAreReadBackFromTheServer() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()

      let project = PersonalProject(title: "Quarterly review")
      XCTAssertTrue(store.saveProject(project))
      var document = PersonalDocument(projectID: project.id)
      document.title = "Planning"
      let file = try DocumentAttachmentInput(name: "note.txt", bytes: Data("hello".utf8))
      document.attachments = [file.metadata]
      let saved = await store.saveDocument(document, importing: [file])
      XCTAssertTrue(saved)

      let other = makeStore(server)
      await other.loadPersonalWork()
      XCTAssertEqual(other.document(document.id)?.title, "Planning")
      XCTAssertEqual(other.project(project.id)?.title, "Quarterly review")
      let bytes = try await other.attachmentData(file.metadata.id, in: document.id)
      XCTAssertEqual(bytes, Data("hello".utf8))

      let deleted = await other.deleteDocument(document.id)
      XCTAssertTrue(deleted)
      XCTAssertTrue(server.attachments.isEmpty)
      XCTAssertEqual(server.records.count, 1)
    }

    func testRejectedWriteRestoresWhatTheServerHolds() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()
      server.rejectWrites = true

      let project = PersonalProject(title: "Never stored")
      XCTAssertTrue(store.saveProject(project))
      await store.flushPersonalWork()

      XCTAssertNil(store.project(project.id))
      XCTAssertEqual(store.feedbackKey, "personal.error.save")
    }

    func testWritesAreRefusedUntilTheServerHasAnswered() {
      let store = makeStore(FakeAccountServer())
      XCTAssertFalse(store.saveProject(PersonalProject(title: "Too early")))
    }

    private func makeStore(_ server: FakeAccountServer) -> PrototypeStore {
      let api = ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"),
        transport: ServerAccountDataStubTransport { server.handle($0) })
      return PrototypeStore(personalPersistence: ServerPersonalWork(api: api))
    }
  }

  /// The account-data and attachment routes, held in memory.
  private final class FakeAccountServer: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var records: [String: [String: Any]] = [:]
    private(set) var attachments: [String: String] = [:]
    var rejectWrites = false

    func handle(_ request: URLRequest) -> (Int, Data) {
      lock.withLock {
        let method = request.httpMethod ?? "GET"
        if rejectWrites, method != "GET" { return (500, Data()) }
        guard let url = request.url else { return (400, Data()) }
        let body =
          request.httpBody.flatMap {
            try? JSONSerialization.jsonObject(with: $0) as? [String: Any]
          } ?? [:]
        return url.path.contains("/attachments/")
          ? attachment(method, id: url.lastPathComponent, body: body)
          : record(method, url: url, body: body)
      }
    }

    private func attachment(_ method: String, id: String, body: [String: Any]) -> (Int, Data) {
      switch method {
      case "PUT": attachments[id] = body["contentsBase64"] as? String
      case "DELETE": attachments[id] = nil
      default:
        guard let contents = attachments[id] else { return (404, Data()) }
        return (200, json(["id": id, "contentsBase64": contents]))
      }
      return (204, Data())
    }

    private func record(_ method: String, url: URL, body: [String: Any]) -> (Int, Data) {
      switch method {
      case "GET":
        let kind = URLComponents(url: url, resolvingAgainstBaseURL: false)?
          .queryItems?.first { $0.name == "kind" }?.value
        return (200, json(["records": records.values.filter { $0["kind"] as? String == kind }]))
      case "POST":
        let id = UUID().uuidString.lowercased()
        let stamp = "2027-01-01T00:00:00.000Z"
        let created: [String: Any] = [
          "id": id, "kind": body["kind"] ?? "", "revision": 1,
          "payload": body["payload"] ?? [:], "createdAt": stamp, "updatedAt": stamp,
        ]
        records[id] = created
        return (201, json(created))
      case "PUT":
        let id = url.lastPathComponent
        guard var updated = records[id] else { return (404, Data()) }
        updated["revision"] = (updated["revision"] as? Int ?? 0) + 1
        updated["payload"] = body["payload"]
        records[id] = updated
        return (200, json(updated))
      default:
        records[url.lastPathComponent] = nil
        return (204, Data())
      }
    }

    private func json(_ value: Any) -> Data {
      (try? JSONSerialization.data(withJSONObject: value)) ?? Data()
    }
  }
#endif
