#if canImport(Tallylane)
  @testable import Tallylane
  import XCTest

  @MainActor
  final class AutomationCloudIntakeTests: XCTestCase {
    private let request = CloudAutomationRequest(
      input: .draft(locale: "vi-VN", answers: ["Nhắc xem tiền đi chợ"]),
      consent: .init(provider: .init(name: "Example AI", host: "llm.example.com"), approved: true)
    )
    private let preview = CloudAutomationPreview(kind: .draft, title: "Xem tiền đi chợ")
    private let reply = CloudAutomationReply.draft(
      title: "Xem tiền đi chợ",
      instructions: "Xem vào cuối tuần."
    )

    func testApplyingEventsMovesTheStateForward() {
      XCTAssertEqual(
        AutomationCloudIntakeState.sending.applying(.partial(preview)),
        .streaming(preview)
      )
      XCTAssertEqual(
        AutomationCloudIntakeState.streaming(preview).applying(.final(reply)),
        .completed(reply)
      )
      XCTAssertEqual(
        AutomationCloudIntakeState.streaming(preview).applying(.error(code: "UNAVAILABLE")),
        .failed
      )
    }

    func testSubmitCompletesWithTheFinalReply() async {
      let intake = AutomationCloudIntake(
        events: StubEvents([.partial(preview), .final(reply)])
      )
      await intake.submit(request)
      XCTAssertEqual(intake.state, .completed(reply))
    }

    func testErrorEventFails() async {
      let intake = AutomationCloudIntake(
        events: StubEvents([.partial(preview), .error(code: "UNAVAILABLE")])
      )
      await intake.submit(request)
      XCTAssertEqual(intake.state, .failed)
    }

    func testAStreamThatEndsWithoutAFinalReplyFails() async {
      let intake = AutomationCloudIntake(events: StubEvents([.partial(preview)]))
      await intake.submit(request)
      XCTAssertEqual(intake.state, .failed)
    }

    func testThrownErrorFails() async {
      let intake = AutomationCloudIntake(
        events: StubEvents([], error: StubFailure())
      )
      await intake.submit(request)
      XCTAssertEqual(intake.state, .failed)
    }

    func testResetReturnsToIdle() async {
      let intake = AutomationCloudIntake(events: StubEvents([.final(reply)]))
      await intake.submit(request)
      intake.reset()
      XCTAssertEqual(intake.state, .idle)
    }
  }

  private struct StubFailure: Error {}

  private struct StubEvents: AutomationEventStreaming {
    private let values: [CloudAutomationStreamEvent]
    private let error: (any Error)?

    init(_ values: [CloudAutomationStreamEvent], error: (any Error)? = nil) {
      self.values = values
      self.error = error
    }

    func events(_ request: CloudAutomationRequest) -> AsyncThrowingStream<
      CloudAutomationStreamEvent, Error
    > {
      let values = values
      let error = error
      return AsyncThrowingStream { continuation in
        for value in values { continuation.yield(value) }
        if let error {
          continuation.finish(throwing: error)
        } else {
          continuation.finish()
        }
      }
    }
  }

#endif
