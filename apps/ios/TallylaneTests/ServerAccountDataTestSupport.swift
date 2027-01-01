#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  enum ServerAccountDataTestSupport {
    static let baseURL =
      URL(string: "http://127.0.0.1:3000") ?? { preconditionFailure("invalid base URL") }()
  }

  struct ServerAccountDataStaticTokens: AccessTokenProviding {
    let value: String
    init(_ value: String) { self.value = value }
    func accessToken() async throws -> String { value }
  }

  final class ServerAccountDataStubTransport: ServerAPITransport, @unchecked Sendable {
    private let handler: (URLRequest) throws -> (Int, Data)
    nonisolated(unsafe) private(set) var requests: [URLRequest] = []

    init(handler: @escaping (URLRequest) throws -> (Int, Data)) {
      self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      requests.append(request)
      let (status, data) = try handler(request)
      guard let url = request.url,
        let response = HTTPURLResponse(
          url: url, statusCode: status, httpVersion: nil, headerFields: nil)
      else {
        throw ServerAPIError.invalidResponse
      }
      return (data, response)
    }
  }

  final class ToggleServerTransport: ServerAPITransport, @unchecked Sendable {
    nonisolated(unsafe) var failing = false

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      if failing { throw ServerAPIError.unavailable }
      return (try responseData(for: request.url?.path ?? ""), try response(for: request))
    }

    private func response(for request: URLRequest) throws -> HTTPURLResponse {
      guard let url = request.url,
        let response = HTTPURLResponse(
          url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
      else {
        throw ServerAPIError.invalidResponse
      }
      return response
    }

    private func responseData(for path: String) throws -> Data {
      if path == "/v1/me/sepay/connections" {
        return Data(connectionsJSON.utf8)
      }
      return Data(transactionsJSON.utf8)
    }

    private var connectionsJSON: String {
      """
      {"connections":[{"id":"11111111-1111-4111-8111-111111111111",\
      "label":"MB Bank","status":"active","createdAt":"2026-12-30T10:00:00.000Z",\
      "rotatedAt":null,"revokedAt":null,"lastWebhookAt":null}]}
      """
    }

    private var transactionsJSON: String {
      """
      {"items":[{"id":"22222222-2222-4222-8222-222222222222","provider":"sepay",\
      "providerTransactionId":"sepay-1","bankCode":"MB","accountNumber":"0123",\
      "subAccount":null,"referenceCode":"REF-1","content":"Rent","description":null,\
      "direction":"out","amountMinorUnits":"100000","accumulatedMinorUnits":null,\
      "currency":"VND","occurredAt":null,"possibleDuplicate":false,\
      "possibleDuplicateOfId":null,"receivedAt":"2026-12-30T10:00:00.000Z"}],\
      "next":null}
      """
    }
  }

  final class FeedTransport: ServerAPITransport, @unchecked Sendable {
    private let server: FeedServer

    init(server: FeedServer) {
      self.server = server
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
      guard let url = request.url,
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
        let response = HTTPURLResponse(
          url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
      else {
        throw ServerAPIError.invalidResponse
      }
      var cursor: String?
      var kind: String?
      for item in components.queryItems ?? [] {
        if item.name == "cursor" { cursor = item.value }
        if item.name == "kind" { kind = item.value }
      }
      return (try server.feed(cursor: cursor, kind: kind), response)
    }
  }

  final class FeedServer: @unchecked Sendable {
    private struct Entry {
      let seq: String
      let kind: String
      let recordID: UUID
      let revision: Int
      let payload: String
      let updatedAt: String
      let deletedAt: String?
    }

    let workID = feedUUID("99999999-9999-4999-8999-999999999999")
    private let artifactID = feedUUID("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")
    private var entries: [Entry] = []

    init(empty: Bool = false) {
      guard !empty else { return }
      entries = [
        Entry(
          seq: "1", kind: "work", recordID: workID, revision: 1,
          payload: #"{"title":"First"}"#, updatedAt: "2026-12-30T10:00:00.000Z", deletedAt: nil),
        Entry(
          seq: "2", kind: "artifact", recordID: artifactID, revision: 1,
          payload: #"{"documentId":"doc-1"}"#, updatedAt: "2026-12-30T10:01:00.000Z",
          deletedAt: nil),
      ]
    }

    func appendNewerThenOlderWorkRevisions() {
      entries.append(
        Entry(
          seq: "3", kind: "work", recordID: workID, revision: 2,
          payload: #"{"title":"Renamed"}"#, updatedAt: "2026-12-30T10:03:00.000Z",
          deletedAt: nil))
      entries.append(
        Entry(
          seq: "4", kind: "work", recordID: workID, revision: 1,
          payload: #"{"title":"Stale"}"#, updatedAt: "2026-12-30T10:04:00.000Z",
          deletedAt: nil))
    }

    func appendTombstoneThenOlderWorkRevision() {
      entries.append(
        Entry(
          seq: "3", kind: "work", recordID: workID, revision: 2,
          payload: #"{"title":"First"}"#, updatedAt: "2026-12-30T10:03:00.000Z",
          deletedAt: "2026-12-30T10:03:00.000Z"))
      entries.append(
        Entry(
          seq: "4", kind: "work", recordID: workID, revision: 1,
          payload: #"{"title":"Stale"}"#, updatedAt: "2026-12-30T10:04:00.000Z",
          deletedAt: nil))
    }

    func appendReviseWorkAndDeleteArtifact() {
      entries.append(
        Entry(
          seq: "3", kind: "work", recordID: workID, revision: 2,
          payload: #"{"title":"Renamed"}"#, updatedAt: "2026-12-30T10:03:00.000Z",
          deletedAt: nil))
      entries.append(
        Entry(
          seq: "4", kind: "artifact", recordID: artifactID, revision: 2,
          payload: #"{"documentId":"doc-1"}"#, updatedAt: "2026-12-30T10:04:00.000Z",
          deletedAt: "2026-12-30T10:04:00.000Z"))
    }

    func feed(cursor: String?, kind: String?) throws -> Data {
      let after = cursor.flatMap(Int.init) ?? 0
      let filtered = entries.filter {
        (Int($0.seq) ?? 0) > after && (kind == nil || $0.kind == kind)
      }
      let changes = filtered.map(changeJSON)
      let next = filtered.last?.seq ?? "null"
      let nextJSON = next == "null" ? "null" : "\"\(next)\""
      let body = "{\"changes\":[\(changes.joined(separator: ","))],\"next\":\(nextJSON)}"
      return Data(body.utf8)
    }

    private func changeJSON(_ entry: Entry) -> String {
      let deleted = entry.deletedAt.map { "\"\($0)\"" } ?? "null"
      let id = entry.recordID.uuidString.lowercased()
      let record = """
        {"id":"\(id)","kind":"\(entry.kind)","revision":\(entry.revision),\
        "payload":\(entry.payload),"createdAt":"2026-12-30T09:00:00.000Z",\
        "updatedAt":"\(entry.updatedAt)","deletedAt":\(deleted)}
        """
      return "{\"seq\":\"\(entry.seq)\",\"record\":\(record)}"
    }
  }

  private func feedUUID(_ value: String) -> UUID {
    UUID(uuidString: value) ?? { preconditionFailure("invalid uuid") }()
  }
#endif
