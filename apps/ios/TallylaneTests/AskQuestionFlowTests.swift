import XCTest

@testable import TallylanePrototype

final class AskQuestionFlowTests: XCTestCase {
  func testSingleChoiceSummaryContainsSelectedAnswerAndQuestion() throws {
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Bạn muốn nhắc khi nào?", mode: .single,
        options: [
          .init(id: "weekly", label: "Hằng tuần", note: "Nhắc mỗi tuần"),
          .init(id: "monthly", label: "Hằng tháng", note: "Nhắc mỗi tháng"),
        ]))
    var flow = try XCTUnwrap(AskQuestionFlow(questions: [question]))

    XCTAssertNil(flow.submit())
    XCTAssertTrue(flow.select(optionID: "weekly"))
    let answer = try XCTUnwrap(flow.submit()?.first)
    XCTAssertEqual(answer.question, "Bạn muốn nhắc khi nào?")
    XCTAssertEqual(answer.answers, ["Hằng tuần"])
  }

  func testMultipleChoiceAcceptsExamplesAndCustomAnswer() throws {
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "sources", prompt: "Dùng nguồn nào?", mode: .multiple,
        options: [
          .init(id: "cash", label: "Tiền mặt", note: "Giao dịch tiền mặt"),
          .init(id: "wallet", label: "Ví", note: "Giao dịch từ ví"),
        ]))
    var flow = try XCTUnwrap(AskQuestionFlow(questions: [question]))

    XCTAssertTrue(flow.select(optionID: "cash"))
    XCTAssertTrue(flow.select(optionID: "wallet"))
    flow.setCustomAnswer("Tài khoản khác")
    XCTAssertEqual(flow.submit()?.first?.answers, ["Tiền mặt", "Ví", "Tài khoản khác"])
    XCTAssertTrue(flow.select(optionID: "cash"))
    XCTAssertEqual(flow.submit()?.first?.answers, ["Ví", "Tài khoản khác"])
  }

  func testQuestionNavigationPreservesAnswersAndRequiresEveryAnswer() throws {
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
    var flow = try XCTUnwrap(AskQuestionFlow(questions: [first, second]))
    XCTAssertTrue(flow.select(optionID: "a"))
    XCTAssertTrue(flow.next())
    XCTAssertNil(flow.submit())
    flow.setCustomAnswer("Câu trả lời riêng")
    XCTAssertTrue(flow.previous())
    XCTAssertTrue(flow.next())
    let answers = try XCTUnwrap(flow.submit())
    XCTAssertEqual(answers.map(\.question), ["Câu một?", "Câu hai?"])
    XCTAssertEqual(answers.map(\.answers), [["Một"], ["Câu trả lời riêng"]])
    XCTAssertFalse(flow.next())
  }

  func testClosingQuestionDoesNotSubmitOrAllowFurtherAnswers() throws {
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Bạn muốn nhắc khi nào?", mode: .single,
        options: [
          .init(id: "weekly", label: "Hằng tuần", note: "Nhắc mỗi tuần"),
          .init(id: "monthly", label: "Hằng tháng", note: "Nhắc mỗi tháng"),
        ]))
    var flow = try XCTUnwrap(AskQuestionFlow(questions: [question]))
    XCTAssertTrue(flow.select(optionID: "weekly"))
    flow.close()

    XCTAssertNil(flow.submit())
    XCTAssertFalse(flow.select(optionID: "monthly"))
  }

  func testVisibleStateTracksSelectionAndCustomText() throws {
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "frequency", prompt: "Bạn muốn nhắc khi nào?", mode: .single,
        options: [
          .init(id: "weekly", label: "Hằng tuần", note: "Nhắc mỗi tuần"),
          .init(id: "monthly", label: "Hằng tháng", note: "Nhắc mỗi tháng"),
        ]))
    var flow = try XCTUnwrap(AskQuestionFlow(questions: [question]))
    XCTAssertEqual(flow.currentQuestion.id, "frequency")
    XCTAssertEqual(flow.position, 1)
    XCTAssertEqual(flow.questionCount, 1)
    XCTAssertTrue(flow.select(optionID: "weekly"))
    XCTAssertEqual(flow.selectedOptionIDs, ["weekly"])
    flow.setCustomAnswer("Mỗi quý")
    XCTAssertTrue(flow.selectedOptionIDs.isEmpty)
    XCTAssertEqual(flow.customAnswer, "Mỗi quý")
    XCTAssertEqual(flow.submit()?.first?.answers, ["Mỗi quý"])
  }
}
