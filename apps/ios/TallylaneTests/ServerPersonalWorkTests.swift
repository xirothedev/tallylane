#if canImport(Tallylane)
  import GRDB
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

    func testDeviceDatabaseMovesToTheAccountOnce() async throws {
      let folder = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      let project = PersonalProject(title: "From the old build")
      try writeLegacyDatabase(
        .init(tasks: [], removedFixtureTaskIDs: [], projects: [project], documents: []), in: folder)
      let server = FakeAccountServer()

      let store = makeStore(server, legacy: LegacyPersonalWork(directory: folder))
      await store.loadPersonalWork()

      XCTAssertEqual(store.project(project.id)?.title, "From the old build")
      XCTAssertEqual(server.records.count, 1)
      XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func testDeviceDatabaseStaysWhenTheServerRejectsIt() async throws {
      let folder = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: folder) }
      try writeLegacyDatabase(
        .init(
          tasks: [], removedFixtureTaskIDs: [], projects: [PersonalProject(title: "Kept")],
          documents: []), in: folder)
      let server = FakeAccountServer()
      server.rejectWrites = true

      await makeStore(server, legacy: LegacyPersonalWork(directory: folder)).loadPersonalWork()

      XCTAssertTrue(
        FileManager.default.fileExists(
          atPath: folder.appendingPathComponent("workspace.sqlite").path)
      )
    }

    private func writeLegacyDatabase(_ snapshot: PersonalWorkSnapshot, in folder: URL) throws {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let database = try DatabaseQueue(path: folder.appendingPathComponent("workspace.sqlite").path)
      let bytes = try PropertyListEncoder().encode(snapshot)
      try database.write { connection in
        try connection.execute(
          sql: "CREATE TABLE workspace (id INTEGER PRIMARY KEY, revision TEXT, snapshot BLOB)")
        try connection.execute(
          sql: "CREATE TABLE document_file (id TEXT PRIMARY KEY, contents BLOB)")
        try connection.execute(
          sql: "INSERT INTO workspace VALUES (1, 'r', ?)", arguments: [bytes])
      }
    }

    func testAutomationsAreReadBackFromTheServer() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()
      let id = try XCTUnwrap(
        store.appendAutomationDraft(title: "Weekly look", instructions: "Summarize the week"))
      let proposal = try XCTUnwrap(store.draftFromInbox("spending-finding"))
      XCTAssertTrue(store.deleteAutomation(id: "subscriptions"))
      await store.flushPersonalWork()

      let other = makeStore(server)
      await other.loadPersonalWork()

      XCTAssertEqual(other.item(id)?.customTitle, "Weekly look")
      XCTAssertEqual(other.item(id)?.status, .draft)
      XCTAssertEqual(other.item(proposal)?.originInboxID, "spending-finding")
      XCTAssertEqual(other.inboxItem("spending-finding")?.workID, proposal)
      XCTAssertEqual(other.inboxItem("spending-finding")?.outcome, .accepted)
      XCTAssertNil(other.item("subscriptions"))

      XCTAssertTrue(other.deleteAutomation(id: id))
      await other.flushPersonalWork()
      let third = makeStore(server)
      await third.loadPersonalWork()
      XCTAssertNil(third.item(id))
    }

    func testApprovalAndPauseAreReadBackFromTheServer() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()
      store.approve("rent-draft")
      store.togglePause("weekly-check")
      await store.flushPersonalWork()

      let other = makeStore(server)
      await other.loadPersonalWork()

      XCTAssertEqual(other.item("rent-draft")?.status, .approvedDemo)
      XCTAssertEqual(other.item("weekly-check")?.status, .paused)
      XCTAssertEqual(other.inboxItem("rent-proposal")?.outcome, .accepted)
    }

    func testRefusedWritesLeaveInboxChatAndSamplesAsTheyWere() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()
      server.rejectWrites = true

      XCTAssertTrue(store.deleteAutomation(id: "subscriptions"))
      await store.flushPersonalWork()
      XCTAssertNotNil(store.item("subscriptions"))
      XCTAssertNil(store.automationReference(id: "subscriptions"))
      XCTAssertEqual(store.refusedWrites, 1)

      XCTAssertNotNil(store.draftFromInbox("spending-finding"))
      await store.flushPersonalWork()
      XCTAssertEqual(store.inboxItem("spending-finding")?.outcome, .pending)

      store.approve("rent-draft")
      await store.flushPersonalWork()
      XCTAssertEqual(store.inboxItem("rent-proposal")?.outcome, .pending)

      let id = try XCTUnwrap(store.appendAutomationDraft(title: "Refused", instructions: "Never"))
      await store.flushPersonalWork()
      XCTAssertNil(store.item(id))
      XCTAssertFalse(
        store.messages.contains {
          if case .automationDraft(id) = $0.content { true } else { false }
        })
    }

    func testDeleteAllKeepsAutomationsStillBeingWritten() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()
      XCTAssertTrue(store.saveProject(PersonalProject(title: "Goes")))
      let id = try XCTUnwrap(store.appendAutomationDraft(title: "Stays", instructions: "Keep"))
      XCTAssertTrue(store.deleteAutomation(id: "subscriptions"))

      let cleared = await store.clearPersonalWork()
      XCTAssertTrue(cleared)

      let other = makeStore(server)
      await other.loadPersonalWork()
      XCTAssertEqual(other.item(id)?.customTitle, "Stays")
      XCTAssertNil(other.item("subscriptions"))
      XCTAssertTrue(other.projects.isEmpty)
    }

    func testScopedAutomationCanBeApprovedWithoutSamples() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      store.load(.empty)
      await store.loadPersonalWork()
      let id = try XCTUnwrap(
        store.appendAutomationDraft(title: "Weekly look", instructions: "Summarize the week"))
      store.approve(id)
      XCTAssertEqual(store.item(id)?.status, .draft, "Nothing to read yet")

      let account = AutomationDataScope.bankAccount(bankCode: "MB", accountNumber: "0123456789")
      var configuration = try XCTUnwrap(store.item(id)?.automation)
      configuration.dataScope = account
      XCTAssertTrue(
        store.editAutomation(
          id, title: "Weekly look", configuration: configuration, sourceIDs: []))
      store.approve(id)
      XCTAssertEqual(store.item(id)?.status, .approvedDemo)
      XCTAssertTrue(store.mockRun(id))
      await store.flushPersonalWork()

      let other = makeStore(server)
      other.load(.empty)
      await other.loadPersonalWork()
      XCTAssertEqual(other.item(id)?.status, .approvedDemo)
      XCTAssertEqual(other.item(id)?.automation?.dataScope, account)
    }

    func testChangingTheScopeAsksForApprovalAgain() async throws {
      let store = makeStore(FakeAccountServer())
      store.load(.empty)
      await store.loadPersonalWork()
      let id = try XCTUnwrap(
        store.appendAutomationDraft(title: "Weekly look", instructions: "Summarize the week"))
      var configuration = try XCTUnwrap(store.item(id)?.automation)
      configuration.dataScope = .allTransactions
      XCTAssertTrue(
        store.editAutomation(id, title: "Weekly look", configuration: configuration, sourceIDs: []))
      store.approve(id)
      configuration.dataScope = .bankAccount(bankCode: nil, accountNumber: "42")
      XCTAssertTrue(
        store.editAutomation(id, title: "Weekly look", configuration: configuration, sourceIDs: []))
      XCTAssertEqual(store.item(id)?.status, .awaitingApproval)
    }

    /// The app empties the workspace when a server is configured, so no sample reaches an account.
    func testConnectedWorkspaceStoresOnlyWhatTheUserCreated() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      store.load(.empty)
      await store.loadPersonalWork()
      XCTAssertTrue(store.work.isEmpty)
      let id = try XCTUnwrap(
        store.appendAutomationDraft(title: "Weekly look", instructions: "Summarize the week"))
      await store.flushPersonalWork()

      let other = makeStore(server)
      other.load(.empty)
      await other.loadPersonalWork()

      XCTAssertEqual(other.work.map(\.id), [id])
      XCTAssertEqual(server.records.count, 1)
    }

    func testRejectedAutomationWriteRestoresTheSample() async throws {
      let server = FakeAccountServer()
      let store = makeStore(server)
      await store.loadPersonalWork()
      let before = try XCTUnwrap(store.item("rent-draft"))
      server.rejectWrites = true

      XCTAssertTrue(store.editDraft("rent-draft", title: "Changed", schedule: "Monday"))
      await store.flushPersonalWork()

      XCTAssertEqual(store.item("rent-draft"), before)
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

    private func makeStore(
      _ server: FakeAccountServer, legacy: LegacyPersonalWork? = nil
    ) -> PrototypeStore {
      let api = ServerAPIClient(
        baseURL: ServerAccountDataTestSupport.baseURL,
        tokens: ServerAccountDataStaticTokens("test-token"),
        transport: ServerAccountDataStubTransport { server.handle($0) })
      return PrototypeStore(personalPersistence: ServerPersonalWork(api: api, legacy: legacy))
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
