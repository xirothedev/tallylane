#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  final class AutomationEventStreamTests: XCTestCase {
    private static let stubBaseURL =
      URL(string: "http://127.0.0.1:3000") ?? { preconditionFailure("invalid stub base URL") }()
    private static let stubDraftURL =
      URL(string: "http://127.0.0.1:3000/v1/me/cloud-ai/automation-draft")
      ?? { preconditionFailure("invalid stub draft URL") }()

    func testParsesOneEventAcrossLines() {
      var parser = AutomationEventParser()
      XCTAssertNil(parser.consume("event: partial"))
      XCTAssertNil(parser.consume("data: {"))
      XCTAssertEqual(
        parser.consume(""),
        AutomationServerEvent(name: "partial", data: Data("{".utf8))
      )
    }

    func testJoinsDataLinesAndDefaultsTheEventName() {
      var parser = AutomationEventParser()
      XCTAssertNil(parser.consume("data: first"))
      XCTAssertNil(parser.consume("data: second"))
      XCTAssertEqual(
        parser.consume(""),
        AutomationServerEvent(name: "message", data: Data("first\nsecond".utf8))
      )
    }

    func testIgnoresCommentsAndHandlesCRLF() {
      var parser = AutomationEventParser()
      XCTAssertNil(parser.consume(": keep-alive"))
      XCTAssertNil(parser.consume("event: final\r"))
      XCTAssertNil(parser.consume("data: {}\r"))
      XCTAssertEqual(
        parser.consume("\r"),
        AutomationServerEvent(name: "final", data: Data("{}".utf8))
      )
    }

    func testDoesNotEmitAnEventWithoutData() {
      var parser = AutomationEventParser()
      XCTAssertNil(parser.consume("event: partial"))
      XCTAssertNil(parser.consume(""))
    }

    func testPostsTheRequestWithTheBearerToken() async throws {
      let transport = RecordingTransport([
        .init(name: "partial", data: Data(#"{"type":"partial","reply":{"title":"Review"}}"#.utf8)),
        .init(
          name: "final",
          data: Data(
            #"{"type":"final","reply":{"kind":"draft","title":"Review","instructions":"Friday"}}"#
              .utf8
          )
        ),
      ])
      let client = AutomationStreamClient(
        baseURL: Self.stubBaseURL,
        tokens: StaticTokens("test-token"),
        transport: transport
      )
      let request = CloudAutomationRequest(
        input: .draft(locale: "vi-VN", answers: ["Nhắc xem tiền đi chợ"]),
        consent: .init(provider: .init(name: "Example AI", host: "llm.example.com"), approved: true)
      )
      let events = try await collect(client.events(request))

      XCTAssertEqual(
        events,
        [
          .partial(.init(title: "Review")),
          .final(.draft(title: "Review", instructions: "Friday")),
        ]
      )
      let recorded = try XCTUnwrap(transport.request)
      XCTAssertEqual(recorded.url?.path, "/v1/me/cloud-ai/automation-draft")
      XCTAssertEqual(recorded.httpMethod, "POST")
      XCTAssertEqual(recorded.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
      XCTAssertEqual(recorded.value(forHTTPHeaderField: "Content-Type"), "application/json")
      XCTAssertEqual(
        try JSONDecoder().decode(
          CloudAutomationRequestFixture.self,
          from: try XCTUnwrap(recorded.httpBody)
        ),
        CloudAutomationRequestFixture(
          input: .init(
            operation: "draft",
            locale: "vi-VN",
            answers: ["Nhắc xem tiền đi chợ"],
            title: nil,
            instructions: nil,
            request: nil
          ),
          consent: .init(
            provider: .init(name: "Example AI", host: "llm.example.com"), approved: true)
        )
      )
    }

    func testStopsAfterTheFinalEvent() async throws {
      let transport = RecordingTransport([
        .init(
          name: "final",
          data: Data(#"{"type":"final","reply":{"kind":"question","question":"When?"}}"#.utf8)),
        .init(name: "error", data: Data(#"{"type":"error","code":"UNAVAILABLE"}"#.utf8)),
      ])
      let client = AutomationStreamClient(
        baseURL: Self.stubBaseURL,
        tokens: StaticTokens("token"),
        transport: transport
      )
      let events = try await collect(
        client.events(
          .init(
            input: .draft(locale: "en", answers: ["a"]),
            consent: .init(
              provider: .init(name: "Example AI", host: "llm.example.com"), approved: true))
        )
      )
      XCTAssertEqual(events, [.final(.question("When?"))])
    }

    func testPropagatesTokenAndTransportFailures() async {
      let client = AutomationStreamClient(
        baseURL: Self.stubBaseURL,
        tokens: FailingTokens(),
        transport: RecordingTransport([])
      )
      do {
        _ = try await collect(
          client.events(
            .init(
              input: .draft(locale: "en", answers: ["a"]),
              consent: .init(
                provider: .init(name: "Example AI", host: "llm.example.com"), approved: true))
          )
        )
        XCTFail("Expected the token failure")
      } catch {
        XCTAssertTrue(error is FailingTokens.Failure)
      }
    }

    func testURLSessionTransportParsesServerSentEvents() async throws {
      let session = stubbedSession(
        status: 200,
        body:
          "event: partial\ndata: {\"type\":\"partial\",\"reply\":{\"title\":\"A\"}}\n\n"
          + "event: final\ndata: {\"type\":\"final\",\"reply\":{\"kind\":\"question\","
          + "\"question\":\"Q?\"}}\n\n"
      )
      var events: [AutomationServerEvent] = []
      for try await event in URLSessionAutomationTransport(session: session).events(
        for: URLRequest(url: Self.stubDraftURL)
      ) {
        events.append(event)
      }
      XCTAssertEqual(events.map(\.name), ["partial", "final"])
    }

    func testURLSessionTransportRejectsAnUnauthorizedResponse() async {
      let session = stubbedSession(status: 401, body: "")
      do {
        for try await _ in URLSessionAutomationTransport(session: session).events(
          for: URLRequest(
            url: Self.stubDraftURL)
        ) {}
        XCTFail("Expected an unauthorized error")
      } catch {
        XCTAssertEqual(error as? AutomationStreamError, .unauthorized)
      }
    }

    private func stubbedSession(status: Int, body: String) -> URLSession {
      guard let url = URL(string: "http://127.0.0.1:3000"),
        let response = HTTPURLResponse(
          url: url,
          statusCode: status,
          httpVersion: nil,
          headerFields: ["Content-Type": "text/event-stream"])
      else {
        preconditionFailure("stub response could not be built")
      }
      StubURLProtocol.response = (response, Data(body.utf8))
      let configuration = URLSessionConfiguration.ephemeral
      configuration.protocolClasses = [StubURLProtocol.self]
      return URLSession(configuration: configuration)
    }

    private func collect(
      _ stream: AsyncThrowingStream<CloudAutomationStreamEvent, Error>
    ) async throws -> [CloudAutomationStreamEvent] {
      var events: [CloudAutomationStreamEvent] = []
      for try await event in stream { events.append(event) }
      return events
    }
  }

  private struct StaticTokens: AccessTokenProviding {
    let value: String
    init(_ value: String) { self.value = value }
    func accessToken() async throws -> String { value }
  }

  private struct FailingTokens: AccessTokenProviding {
    struct Failure: Error {}
    func accessToken() async throws -> String { throw Failure() }
  }

  private class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var response: (HTTPURLResponse, Data)?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
      guard let (response, data) = Self.response else { return }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
  }

  private final class RecordingTransport: AutomationEventTransport, @unchecked Sendable {
    nonisolated(unsafe) var request: URLRequest?
    private let events: [AutomationServerEvent]

    init(_ events: [AutomationServerEvent]) { self.events = events }

    func events(for request: URLRequest) -> AsyncThrowingStream<AutomationServerEvent, Error> {
      self.request = request
      let events = events
      return AsyncThrowingStream { continuation in
        for event in events { continuation.yield(event) }
        continuation.finish()
      }
    }
  }

  private struct CloudAutomationRequestFixture: Decodable, Equatable {
    struct Input: Decodable, Equatable {
      let operation: String
      let locale: String
      let answers: [String]?
      let title: String?
      let instructions: String?
      let request: String?
    }
    struct Consent: Decodable, Equatable {
      let provider: CloudAutomationProvider
      let approved: Bool
    }
    let input: Input
    let consent: Consent
  }

#endif
