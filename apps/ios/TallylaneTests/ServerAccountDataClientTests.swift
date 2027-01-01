#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  final class ServerAccountDataClientTests: XCTestCase {
    func testSePayClientUsesBearerAndDecodesConnectionsAndFeed() async throws {
      let connectionID = try XCTUnwrap(UUID(uuidString: "11111111-1111-4111-8111-111111111111"))
      let transactionID = try XCTUnwrap(UUID(uuidString: "22222222-2222-4222-8222-222222222222"))
      let transport = ServerAccountDataStubTransport {
        try self.handleSepayRequest($0, connectionID: connectionID, transactionID: transactionID)
      }
      let client = SepayAPIClient(
        api: ServerAPIClient(
          baseURL: ServerAccountDataTestSupport.baseURL,
          tokens: ServerAccountDataStaticTokens("test-token"),
          transport: transport
        )
      )

      let issued = try await client.createConnection(label: "  MB Bank  ")
      XCTAssertEqual(issued.connection.id, connectionID)
      let expectedURL = "https://api.example.test/v1/webhooks/sepay/token"
      XCTAssertEqual(issued.webhookURL.absoluteString, expectedURL)
      XCTAssertEqual(issued.apiKey, "sepay_secret")

      let feed = try await client.transactions(limit: 100)
      XCTAssertEqual(feed.next, "42")
      let transaction = try XCTUnwrap(feed.items.first)
      XCTAssertTrue(transaction.possibleDuplicate)
      XCTAssertEqual(transaction.sourceLabel, "SePay")
      XCTAssertEqual(transaction.displayTitle, "Rent payment")
      XCTAssertEqual(transaction.amountMinorUnitsValue, 100_000)
      XCTAssertEqual(
        transaction.displayAmount(locale: Locale(identifier: "en_US")),
        "-₫100,000")
      // A list row leaves out the year only while it is the current one.
      let day = transaction.occurredDate
      let year = String(Calendar(identifier: .gregorian).component(.year, from: day))
      let locale = Locale(identifier: "en_US")
      XCTAssertFalse(transaction.rowDate(locale: locale, now: day).contains(year))
      XCTAssertTrue(
        transaction.rowDate(locale: locale, now: day.addingTimeInterval(400 * 86_400))
          .contains(year))
    }

    func testAccountDataClientUsesRevisionHeaderAndFeedCursor() async throws {
      let id = try XCTUnwrap(UUID(uuidString: "33333333-3333-4333-8333-333333333333"))
      let recordPath = "/v1/me/account-data/work/\(id.uuidString.lowercased())"
      let transport = ServerAccountDataStubTransport {
        try self.handleAccountDataRequest($0, id: id, recordPath: recordPath)
      }
      let client = AccountDataAPIClient(
        api: ServerAPIClient(
          baseURL: ServerAccountDataTestSupport.baseURL,
          tokens: ServerAccountDataStaticTokens("test-token"),
          transport: transport
        )
      )

      let feed = try await client.feed(cursor: "7", kind: .work, limit: 100)
      XCTAssertEqual(feed.next, "8")
      XCTAssertEqual(feed.changes.first?.record.payload["title"], .string("Rent"))

      let updated = try await client.update(
        kind: .work,
        id: id,
        baseRevision: 1,
        payload: ["title": .string("Renamed")]
      )
      XCTAssertEqual(updated.revision, 2)
      XCTAssertEqual(updated.payload["title"], .string("Renamed"))

      try await client.delete(kind: .work, id: id, baseRevision: 2)
    }

    func testReviewSendsAnExplicitNullWhenADecisionIsWithdrawn() async throws {
      let id = UUID()
      let transport = ServerAccountDataStubTransport { _ in (409, Data()) }
      let client = SepayAPIClient(
        api: ServerAPIClient(
          baseURL: ServerAccountDataTestSupport.baseURL,
          tokens: ServerAccountDataStaticTokens("test-token"), transport: transport))

      _ = try? await client.review(id: id, decision: nil, baseRevision: 2)

      let request = try XCTUnwrap(transport.requests.first)
      XCTAssertEqual(request.httpMethod, "PUT")
      XCTAssertEqual(
        request.url?.path, "/v1/me/transactions/\(id.uuidString.lowercased())/review")
      let json = try XCTUnwrap(
        JSONSerialization.jsonObject(with: try XCTUnwrap(request.httpBody)) as? [String: Any])
      XCTAssertTrue(json["decision"] is NSNull)
      XCTAssertEqual(json["baseRevision"] as? Int, 2)
    }

    private func handleSepayRequest(
      _ request: URLRequest,
      connectionID: UUID,
      transactionID: UUID
    ) throws -> (Int, Data) {
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
      switch (request.httpMethod, request.url?.path) {
      case ("POST", "/v1/me/sepay/connections"):
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(request.httpBody)
        let json = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        XCTAssertEqual(json?["label"] as? String, "MB Bank")
        return (201, Data(sepayCredentialsJSON(connectionID: connectionID).utf8))
      case ("GET", "/v1/me/transactions"):
        let url = try XCTUnwrap(request.url)
        let components = try XCTUnwrap(
          URLComponents(url: url, resolvingAgainstBaseURL: false))
        var limit: String?
        for item in components.queryItems ?? [] where item.name == "limit" {
          limit = item.value
        }
        XCTAssertEqual(limit, "100")
        return (200, Data(sepayFeedJSON(transactionID: transactionID).utf8))
      default:
        return (404, Data())
      }
    }

    private func handleAccountDataRequest(
      _ request: URLRequest,
      id: UUID,
      recordPath: String
    ) throws -> (Int, Data) {
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
      switch (request.httpMethod, request.url?.path) {
      case ("GET", "/v1/me/account-data/changes"):
        let url = try XCTUnwrap(request.url)
        let components = try XCTUnwrap(
          URLComponents(url: url, resolvingAgainstBaseURL: false))
        var cursor: String?
        var kind: String?
        var limit: String?
        for item in components.queryItems ?? [] {
          if item.name == "cursor" { cursor = item.value }
          if item.name == "kind" { kind = item.value }
          if item.name == "limit" { limit = item.value }
        }
        XCTAssertEqual(cursor, "7")
        XCTAssertEqual(kind, "work")
        XCTAssertEqual(limit, "100")
        return (200, Data(accountDataFeedJSON(id: id).utf8))
      case ("PUT", recordPath):
        let body = try XCTUnwrap(request.httpBody)
        let json = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        XCTAssertEqual(json?["baseRevision"] as? Int, 1)
        let payload = json?["payload"] as? [String: Any]
        XCTAssertEqual(payload?["title"] as? String, "Renamed")
        return (200, Data(accountDataRecordJSON(id: id).utf8))
      case ("DELETE", recordPath):
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Base-Revision"), "2")
        return (204, Data())
      default:
        return (404, Data())
      }
    }

    private func sepayCredentialsJSON(connectionID: UUID) -> String {
      """
      {
        "connection": {
          "id": "\(connectionID.uuidString.lowercased())",
          "label": "MB Bank",
          "status": "active",
          "createdAt": "2026-12-30T10:00:00.000Z",
          "rotatedAt": null,
          "revokedAt": null,
          "lastWebhookAt": null
        },
        "webhookUrl": "https://api.example.test/v1/webhooks/sepay/token",
        "apiKey": "sepay_secret"
      }
      """
    }

    private func sepayFeedJSON(transactionID: UUID) -> String {
      """
      {
        "items": [
          {
            "id": "\(transactionID.uuidString.lowercased())",
            "provider": "sepay",
            "providerTransactionId": "sepay-1",
            "bankCode": "MB",
            "accountNumber": "0123456789",
            "subAccount": null,
            "referenceCode": "REF-1",
            "content": "Rent payment",
            "description": null,
            "direction": "out",
            "amountMinorUnits": "100000",
            "accumulatedMinorUnits": null,
            "currency": "VND",
            "occurredAt": "2026-12-30T09:00:00Z",
            "possibleDuplicate": true,
            "possibleDuplicateOfId": null,
            "receivedAt": "2026-12-30T10:00:00.000Z"
          }
        ],
        "next": "42"
      }
      """
    }

    private func accountDataFeedJSON(id: UUID) -> String {
      """
      {
        "changes": [
          {
            "seq": "8",
            "record": {
              "id": "\(id.uuidString.lowercased())",
              "kind": "work",
              "revision": 2,
              "payload": {"title": "Rent"},
              "createdAt": "2026-12-30T10:00:00.000Z",
              "updatedAt": "2026-12-30T11:00:00.000Z",
              "deletedAt": null
            }
          }
        ],
        "next": "8"
      }
      """
    }

    private func accountDataRecordJSON(id: UUID) -> String {
      """
      {
        "id": "\(id.uuidString.lowercased())",
        "kind": "work",
        "revision": 2,
        "payload": {"title": "Renamed"},
        "createdAt": "2026-12-30T10:00:00.000Z",
        "updatedAt": "2026-12-30T12:00:00.000Z",
        "deletedAt": null
      }
      """
    }
  }
#endif
