import XCTest

@testable import TallylanePrototype

@MainActor
final class ChatQuestionStoreTests: XCTestCase {
  func testSubmittingQuestionAddsOneSummaryAndScriptedResponse() async throws {
    let store = PrototypeStore()
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Bạn muốn nhắc khi nào?", mode: .single,
        options: [
          .init(id: "weekly", label: "Hằng tuần", note: "Nhắc mỗi tuần"),
          .init(id: "monthly", label: "Hằng tháng", note: "Nhắc mỗi tháng"),
        ]))
    XCTAssertTrue(store.startQuestions([question]))
    XCTAssertFalse(store.submitQuestions())
    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertTrue(store.selectQuestionOption("weekly"))
    XCTAssertTrue(store.submitQuestions())
    XCTAssertFalse(store.submitQuestions())
    XCTAssertEqual(store.messages.count, 2)
    guard case .questionAnswers(let answers) = store.messages[0].content else {
      return XCTFail("Expected a question-and-answer summary")
    }
    XCTAssertEqual(answers.first?.answers, ["Hằng tuần"])
    guard case .sampleReply = store.messages[1].content else {
      return XCTFail("Expected the scripted follow-up")
    }
  }

  func testClosingQuestionDoesNotSendOrDiscardComposerDraft() async throws {
    let store = PrototypeStore()
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Bạn muốn nhắc khi nào?", mode: .single,
        options: [
          .init(id: "weekly", label: "Hằng tuần", note: "Nhắc mỗi tuần"),
          .init(id: "monthly", label: "Hằng tháng", note: "Nhắc mỗi tháng"),
        ]))
    store.setDraft("Bản nháp đang viết", for: .general)
    XCTAssertTrue(store.startQuestions([question]))
    XCTAssertTrue(store.selectQuestionOption("weekly"))
    store.setChatCompositionActive(true)
    XCTAssertFalse(store.closeQuestions())
    XCTAssertNotNil(store.questionFlow)
    store.setChatCompositionActive(false)
    XCTAssertTrue(store.closeQuestions())
    XCTAssertNil(store.questionFlow)
    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertEqual(store.draft(for: .general), "Bản nháp đang viết")
  }

  func testQuestionControlsKeepEachAnswerWhileNavigating() async throws {
    let first = try XCTUnwrap(
      ChatQuestion(
        id: "first", prompt: "Câu một?", mode: .single,
        options: [
          .init(id: "a", label: "Một", note: "Lựa chọn một"),
          .init(id: "b", label: "Hai", note: "Lựa chọn hai"),
        ]))
    let second = try XCTUnwrap(
      ChatQuestion(
        id: "second", prompt: "Câu hai?", mode: .single,
        options: [
          .init(id: "a", label: "Ba", note: "Lựa chọn ba"),
          .init(id: "b", label: "Bốn", note: "Lựa chọn bốn"),
        ]))
    let store = PrototypeStore()
    XCTAssertTrue(store.startQuestions([first, second]))
    XCTAssertTrue(store.selectQuestionOption("a"))
    XCTAssertTrue(store.nextQuestion())
    store.setQuestionCustomAnswer("Câu trả lời riêng")
    XCTAssertTrue(store.previousQuestion())
    XCTAssertEqual(store.questionFlow?.selectedOptionIDs, ["a"])
    XCTAssertTrue(store.nextQuestion())
    XCTAssertEqual(store.questionFlow?.customAnswer, "Câu trả lời riêng")
    XCTAssertTrue(store.submitQuestions())
  }
}
