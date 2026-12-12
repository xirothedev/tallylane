#if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
  import XCTest

  @testable import TallylanePrototype

  @MainActor
  final class SyntheticCodeChatTests: XCTestCase {
    func testSampleAddsAnIndependentValidatedMessageWithoutChangingDraft() async {
      let store = PrototypeStore()
      store.setDraft("Bản nháp", for: .general)
      XCTAssertTrue(store.runCodeModeSample())
      guard case .codeSampleTotal(let component) = store.messages.last?.content else {
        return XCTFail("Expected a synthetic component")
      }
      XCTAssertEqual(component.total, 200)
      XCTAssertEqual(component.sourceIDs, ["a", "b"])
      XCTAssertEqual(store.draft(for: .general), "Bản nháp")
      XCTAssertTrue(store.automationMessages(id: "rent-draft").isEmpty)
    }

    func testCompositionAndFailureScenarioBlockSample() async {
      let store = PrototypeStore()
      store.setChatCompositionActive(true)
      XCTAssertFalse(store.runCodeModeSample())
      XCTAssertTrue(store.messages.isEmpty)
      store.setChatCompositionActive(false)
      store.load(.failure)
      XCTAssertFalse(store.runCodeModeSample())
      XCTAssertTrue(store.messages.isEmpty)
    }
  }
#endif
