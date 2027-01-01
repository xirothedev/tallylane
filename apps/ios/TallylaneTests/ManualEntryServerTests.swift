#if canImport(Tallylane)
  import Foundation
  import XCTest

  @testable import Tallylane

  @MainActor final class ManualEntryServerTests: XCTestCase {
    func testDraftsRecordsAndHistoryAreReadBackFromTheServer() async throws {
      let server = FakeEntryServer()
      let store = makeStore(server)
      await store.load()

      var draft = ManualEntry.Draft()
      draft.amountText = "45.000"
      draft.note = "Bữa trưa"
      let saved = try await store.writeDraft(draft, id: nil)

      let other = makeStore(server)
      await other.load()
      XCTAssertEqual(other.drafts.map(\.id), [saved.id])
      XCTAssertEqual(other.drafts.first?.draft.note, "Bữa trưa")

      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let pending = try XCTUnwrap(other.drafts.first)
      let preview = try other.makePreview(draft, completingDraftID: pending.id)
      try await other.accept(preview, currentDraft: draft, completingDraftID: pending.id)

      await store.load()
      XCTAssertTrue(store.drafts.isEmpty)
      let record = try XCTUnwrap(store.records.first)
      XCTAssertEqual(record.value.minorUnits, 45_000)

      var edited = record.draft
      edited.note = "Bữa tối"
      try await store.editRecord(record, with: edited)
      await other.load()
      XCTAssertEqual(other.records.first?.version, 2)
      XCTAssertEqual(other.records.first?.revisions.first?.beforeDraft.note, "Bữa trưa")

      try await other.deleteRecord(try XCTUnwrap(other.records.first))
      await store.load()
      XCTAssertTrue(store.records.isEmpty)
    }

    func testDeletingALinkedEntryTakesTheNewVersionOfTheOneThatPointedAtIt() async throws {
      let server = FakeEntryServer()
      let store = makeStore(server)
      await store.load()
      var ids: [UUID] = []
      for _ in 1...2 {
        let draft = completeDraft()
        let preview = try store.makePreview(draft)
        try await store.accept(preview, currentDraft: draft)
        ids.append(preview.id)
      }
      server.link(ids[1], to: ids[0])
      // A fresh store, because an unchanged version keeps the local copy.
      let reader = makeStore(server)
      await reader.load()

      try await reader.deleteRecord(try XCTUnwrap(reader.records.first { $0.id == ids[0] }))

      let remaining = try XCTUnwrap(reader.records.first)
      XCTAssertEqual(remaining.version, 2)
      XCTAssertTrue(remaining.possibleDuplicateOf.isEmpty)
    }

    func testAFailedWriteChangesNothingLocally() async throws {
      let server = FakeEntryServer()
      let store = makeStore(server)
      await store.load()
      server.failure = .rejected
      var draft = ManualEntry.Draft()
      draft.amountText = "1"

      await assertThrowsErrorAsync(try await store.writeDraft(draft, id: nil))
      XCTAssertTrue(store.drafts.isEmpty)
    }

    func testRetryingAfterALostReplyDoesNotAddTheTransactionTwice() async throws {
      let server = FakeEntryServer()
      let store = makeStore(server)
      await store.load()
      let draft = completeDraft()
      let preview = try store.makePreview(draft)
      server.failure = .replyLost

      await assertThrowsErrorAsync(
        try await store.accept(preview, currentDraft: draft))
      // The failed write reloaded the list, which already holds the stored transaction.
      XCTAssertEqual(store.records.map(\.id), [preview.id])
      server.failure = nil
      try await store.accept(preview, currentDraft: draft)

      XCTAssertEqual(store.records.map(\.id), [preview.id])
      XCTAssertEqual(server.items.count, 1)
    }

    func testAPhotoAlreadyInTheAccountIsNotRecordedAgain() async throws {
      let server = FakeEntryServer()
      let store = makeStore(server)
      await store.load()
      var draft = completeDraft()
      draft.retainPhotoFingerprints(["synthetic-photo"])
      try await store.writeDraft(draft, id: nil)

      await assertThrowsErrorAsync(try await store.writeDraft(draft, id: nil)) {
        XCTAssertEqual($0 as? ManualEntry.StorageError, .photoAlreadyCaptured)
      }
      XCTAssertEqual(server.items.count, 1)
    }

    func testAnUnreachableServerMarksTheListUnavailable() async {
      let server = FakeEntryServer()
      server.offline = true
      let store = makeStore(server)
      await store.load()
      XCTAssertTrue(store.unavailable)

      server.offline = false
      await store.load()
      XCTAssertFalse(store.unavailable)
    }

    func testEveryPageIsReadOldestFirst() async throws {
      let server = FakeEntryServer()
      let writer = makeStore(server)
      await writer.load()
      var written: [UUID] = []
      for number in 1...5 {
        var draft = completeDraft()
        draft.note = "\(number)"
        written.append(try await writer.writeDraft(draft, id: nil).id)
      }

      server.pageSize = 2
      let reader = makeStore(server)
      await reader.load()

      XCTAssertEqual(reader.drafts.map(\.id), written)
      XCTAssertFalse(reader.unavailable)
    }

    func testAFullAccountIsReportedAsFull() async throws {
      let server = FakeEntryServer()
      let store = makeStore(server)
      await store.load()
      server.failure = .full

      await assertThrowsErrorAsync(try await store.writeDraft(completeDraft(), id: nil)) {
        XCTAssertEqual($0 as? ManualEntry.StorageError, .full)
        XCTAssertEqual(
          ManualEntry.StorageError.messageKey($0), "server.error.quotaExceeded")
      }
      XCTAssertTrue(store.drafts.isEmpty)
    }

    private func completeDraft() -> ManualEntry.Draft {
      var draft = ManualEntry.Draft()
      draft.amountText = "12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      return draft
    }

    private func makeStore(_ server: FakeEntryServer) -> ManualEntry.Store {
      let api = ServerAPIClient(
        baseURL: URL(fileURLWithPath: "/"), tokens: FixedToken(), transport: server)
      return ManualEntry.Store(persistence: ServerManualEntries(api: api))
    }
  }

  nonisolated private struct FixedToken: AccessTokenProviding {
    func accessToken() async throws -> String { "synthetic-token" }
  }

  /// Keeps entries the way the API does, without revisions checks it does not need here.
  nonisolated private final class FakeEntryServer: ServerAPITransport, @unchecked Sendable {
    enum Failure { case rejected, replyLost, full }

    private let lock = NSLock()
    private(set) var items: [String: [String: Any]] = [:]
    var failure: Failure?
    var offline = false
    var pageSize = 100
    private var writes = 0

    func link(_ id: UUID, to other: UUID) {
      lock.withLock {
        let key = id.uuidString.lowercased()
        var entry = items[key]?["entry"] as? [String: Any]
        entry?["possibleDuplicateOf"] = [other.uuidString.lowercased()]
        items[key]?["entry"] = entry
      }
    }

    private func remove(_ id: String) {
      items[id] = nil
      for (key, item) in items {
        guard var entry = item["entry"] as? [String: Any],
          let links = entry["possibleDuplicateOf"] as? [String], links.contains(id),
          let revision = item["revision"] as? Int
        else { continue }
        entry["possibleDuplicateOf"] = links.filter { $0 != id }
        items[key]?["entry"] = entry
        items[key]?["revision"] = revision + 1
      }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      if offline { throw ServerAPIError.unavailable }
      let (status, body) = lock.withLock { handle(request) }
      guard let url = request.url,
        let response = HTTPURLResponse(
          url: url, statusCode: status, httpVersion: nil, headerFields: nil)
      else { throw ServerAPIError.invalidResponse }
      return (body, response)
    }

    private func handle(_ request: URLRequest) -> (Int, Data) {
      let id = request.url?.lastPathComponent ?? ""
      switch request.httpMethod {
      case "PUT":
        if failure == .rejected { return (500, Data()) }
        if failure == .full { return (403, json(["code": "QUOTA_EXCEEDED"])) }
        store(id, request.httpBody)
        return (failure == .replyLost ? 500 : 200, Data())
      case "DELETE":
        remove(id)
        return (204, Data())
      default:
        return (200, json(page(of: request.url)))
      }
    }

    /// Pages by id, like the API, so creation order has to be restored by the client.
    private func page(of url: URL?) -> [String: Any] {
      let cursor = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
        .queryItems?.first { $0.name == "cursor" }?.value
      let ids = items.keys.sorted().filter { id in cursor.map { id > $0 } ?? true }
      let page = Array(ids.prefix(pageSize))
      let next: Any = ids.count > page.count ? page.last ?? "" : NSNull()
      return ["items": page.compactMap { items[$0] }, "next": next]
    }

    private func store(_ id: String, _ data: Data?) {
      guard let data,
        let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let entry = body["entry"] as? [String: Any], let base = body["baseRevision"] as? Int
      else { return }
      if let current = items[id]?["revision"] as? Int, current == base + 1 { return }
      if let draft = (body["completingDraft"] as? [String: Any])?["id"] as? String {
        items[draft.lowercased()] = nil
      }
      var history = items[id]?["history"] as? [[String: Any]] ?? []
      if let previous = items[id]?["entry"] as? [String: Any],
        previous["status"] as? String == "recorded"
      {
        history.append(["replacedAt": "2027-01-01T00:00:00.000Z", "entry": previous])
      }
      writes += 1
      let createdAt =
        items[id]?["createdAt"] ?? String(format: "2027-01-01T00:00:%02d.000Z", writes)
      items[id] = [
        "id": id, "revision": base + 1, "createdAt": createdAt, "entry": entry, "history": history,
      ]
    }

    private func json(_ value: Any) -> Data {
      (try? JSONSerialization.data(withJSONObject: value)) ?? Data()
    }
  }
#endif
