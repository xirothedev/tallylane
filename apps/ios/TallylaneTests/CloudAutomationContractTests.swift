#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  final class CloudAutomationContractTests: XCTestCase {
    private func decode<T: Decodable>(_: T.Type, _ json: String) throws -> T {
      try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func object(_ value: some Encodable) throws -> NSDictionary {
      let data = try JSONEncoder().encode(value)
      return try XCTUnwrap(
        JSONSerialization.jsonObject(with: data) as? NSDictionary
      )
    }

    func testDecodesPartialDraftAndKeepsMissingFieldsOptional() throws {
      let preview = try decode(
        CloudAutomationPreview.self,
        #"{"kind":"draft","title":"Xem tiền đi chợ"}"#
      )
      XCTAssertEqual(preview.kind, .draft)
      XCTAssertEqual(preview.title, "Xem tiền đi chợ")
      XCTAssertNil(preview.instructions)
      XCTAssertEqual(preview.displayText, "Xem tiền đi chợ")
    }

    func testDecodesFinalDraftAndQuestion() throws {
      XCTAssertEqual(
        try decode(
          CloudAutomationReply.self,
          #"{"kind":"draft","title":"Review","instructions":"Every Friday"}"#
        ),
        .draft(title: "Review", instructions: "Every Friday")
      )
      XCTAssertEqual(
        try decode(CloudAutomationReply.self, #"{"kind":"question","question":"Which day?"}"#),
        .question("Which day?")
      )
    }

    func testDecodesStreamEvents() throws {
      XCTAssertEqual(
        try decode(
          CloudAutomationStreamEvent.self,
          #"{"type":"partial","reply":{"kind":"question","question":"When?"}}"#
        ),
        .partial(CloudAutomationPreview(kind: .question, question: "When?"))
      )
      XCTAssertEqual(
        try decode(
          CloudAutomationStreamEvent.self,
          #"{"type":"final","reply":{"kind":"draft","title":"Review","instructions":"Friday"}}"#
        ),
        .final(.draft(title: "Review", instructions: "Friday"))
      )
      XCTAssertEqual(
        try decode(CloudAutomationStreamEvent.self, #"{"type":"error","code":"UNAVAILABLE"}"#),
        .error(code: "UNAVAILABLE")
      )
    }

    func testOnlyADifferentProviderNeedsFreshApproval() throws {
      let suite = UUID().uuidString
      let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
      defer { defaults.removePersistentDomain(forName: suite) }
      let first = CloudAutomationProvider(name: "Example AI", host: "llm.example.com")
      XCTAssertFalse(first.replaces(CloudAutomationProvider.approved(in: defaults)))
      first.approve(in: defaults)
      XCTAssertFalse(first.replaces(CloudAutomationProvider.approved(in: defaults)))
      let moved = CloudAutomationProvider(name: "Example AI", host: "other.example.com")
      XCTAssertTrue(moved.replaces(CloudAutomationProvider.approved(in: defaults)))
      let renamed = CloudAutomationProvider(name: "Other AI", host: "llm.example.com")
      XCTAssertTrue(renamed.replaces(CloudAutomationProvider.approved(in: defaults)))
    }

    func testSendsALocaleTheAPIAccepts() {
      XCTAssertEqual(CloudAutomationInput.apiLocale(Locale(identifier: "vi_VN")), "vi-VN")
      XCTAssertEqual(CloudAutomationInput.apiLocale(Locale(identifier: "en_VN")), "en-US")
    }

    func testEncodesTheRequestContracts() throws {
      let consent = CloudAutomationConsent(
        provider: .init(name: "Example AI", host: "llm.example.com"), approved: true)
      XCTAssertEqual(
        try object(
          CloudAutomationRequest(
            input: .draft(locale: "vi-VN", answers: ["Nhắc xem tiền đi chợ"]),
            consent: consent
          )
        ),
        [
          "input": [
            "operation": "draft",
            "locale": "vi-VN",
            "answers": ["Nhắc xem tiền đi chợ"],
          ],
          "consent": [
            "provider": ["name": "Example AI", "host": "llm.example.com"], "approved": true,
          ],
        ] as NSDictionary
      )
      XCTAssertEqual(
        try object(
          CloudAutomationRequest(
            input: .revise(
              locale: "en-US",
              title: "Groceries",
              instructions: "Every Friday",
              request: "Move to Monday"
            ),
            consent: consent
          )
        ),
        [
          "input": [
            "operation": "revise",
            "locale": "en-US",
            "title": "Groceries",
            "instructions": "Every Friday",
            "request": "Move to Monday",
          ],
          "consent": [
            "provider": ["name": "Example AI", "host": "llm.example.com"], "approved": true,
          ],
        ] as NSDictionary
      )
    }
  }

#endif
