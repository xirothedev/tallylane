import XCTest

@testable import TallylanePrototype

final class ComplexityClassifierTests: XCTestCase {
  func testSimpleVietnameseAndEnglishQuestionsStayBelowTheThreadThreshold() {
    let vietnamese = ComplexityClassifier.assess(prompt: "Số dư hiện tại là bao nhiêu?")
    let english = ComplexityClassifier.assess(prompt: "What is my remaining spending estimate?")
    XCTAssertFalse(vietnamese.shouldCreateThread)
    XCTAssertFalse(english.shouldCreateThread)
    XCTAssertLessThan(vietnamese.stepCount, ComplexityClassifier.threadStepThreshold)
    XCTAssertLessThan(english.stepCount, ComplexityClassifier.threadStepThreshold)
  }

  func testThreeStepVietnameseAndEnglishRequestsCreateAThread() {
    let vietnamese = ComplexityClassifier.assess(
      prompt: "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch.")
    let english = ComplexityClassifier.assess(
      prompt:
        "List this month's rent payments, compare them with last month, "
        + "then summarize the difference."
    )
    XCTAssertTrue(vietnamese.shouldCreateThread)
    XCTAssertTrue(english.shouldCreateThread)
    XCTAssertGreaterThanOrEqual(vietnamese.stepCount, 3)
    XCTAssertGreaterThanOrEqual(english.stepCount, 3)
  }

  func testNumberedStepsAreCountedAndAModelProposalCannotLiftASimplePrompt() {
    let numbered = ComplexityClassifier.assess(
      prompt: """
        1. Thu thập nguồn
        2. Đối chiếu số liệu
        3. Tóm tắt kết quả
        """)
    XCTAssertEqual(numbered.stepCount, 3)
    XCTAssertTrue(numbered.shouldCreateThread)
    let lifted = ComplexityClassifier.assess(
      prompt: "Xin chào", modelStepCount: 5)
    XCTAssertFalse(lifted.shouldCreateThread)
    XCTAssertEqual(lifted.modelStepCount, 5)
  }

  func testBoundaryAroundThreeSequentialClauses() {
    let two = ComplexityClassifier.assess(
      prompt: "Thu thập giao dịch tiền thuê rồi đối chiếu với tháng trước.")
    let three = ComplexityClassifier.assess(
      prompt: "Thu thập giao dịch tiền thuê rồi đối chiếu với tháng trước rồi tóm tắt chênh lệch.")
    XCTAssertFalse(two.shouldCreateThread)
    XCTAssertTrue(three.shouldCreateThread)
  }
}

@MainActor
final class AgentOrchestratorTests: XCTestCase {
  func testScriptedOrchestratorSpawnsAThreadAndKeepsDetailsOffTheParentMessages() async throws {
    let store = PrototypeStore()
    let orchestrator = ScriptedAgentOrchestrator()
    let prompt =
      "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch."
    let assessment = await orchestrator.classify(prompt: prompt)
    let outcome = AgentThreadRunner.handleMainChatRequest(
      prompt, store: store, assessment: assessment)
    guard case .spawnedThread(let id) = outcome else {
      return XCTFail("Expected a spawned Agent thread")
    }
    XCTAssertTrue(store.messages.isEmpty)
    XCTAssertEqual(store.agentThread(id)?.todo.steps.count, assessment.steps.count)
    XCTAssertTrue(
      AgentThreadRunner.finishThread(
        id: id, store: store, summary: "Đã đối soát xong tiền thuê."))
    XCTAssertEqual(store.agentThread(id)?.status, .completed)
    XCTAssertEqual(store.mainChatThreadCompletions.first?.summary, "Đã đối soát xong tiền thuê.")
    XCTAssertTrue(store.messages.isEmpty)
  }

  func testSimpleRequestDoesNotSpawnAThread() async {
    let store = PrototypeStore()
    let assessment = await ScriptedAgentOrchestrator().classify(
      prompt: "Số dư hiện tại là bao nhiêu?")
    XCTAssertEqual(
      AgentThreadRunner.handleMainChatRequest(
        "Số dư hiện tại là bao nhiêu?", store: store, assessment: assessment),
      .answeredInPlace)
    XCTAssertTrue(store.agentThreadList().isEmpty)
  }

  func testUnavailableModelFallsBackToDeterministicClassification() async {
    let assessment = await ScriptedAgentOrchestrator(modelStepCount: nil).classify(
      prompt:
        "List this month's rent payments, compare them with last month, "
        + "then summarize the difference."
    )
    XCTAssertTrue(assessment.shouldCreateThread)
    XCTAssertNil(assessment.modelStepCount)
  }
}

@MainActor
final class AutomationRunThreadTests: XCTestCase {
  func testEverySuccessfulMockRunCreatesOneBoundAgentThread() throws {
    let store = PrototypeStore()
    store.approve("rent-draft")
    XCTAssertTrue(store.mockRun("rent-draft"))
    let threads = store.agentThreadList(parent: .automation("rent-draft"))
    XCTAssertEqual(threads.count, 1)
    let thread = try XCTUnwrap(store.agentThread(threads[0].id))
    XCTAssertEqual(thread.bindings.map(\.binding), [.work("rent-draft")])
    XCTAssertEqual(thread.status, .completed)
    XCTAssertNotNil(store.inboxItem("mock-run-rent-draft"))
    XCTAssertTrue(store.mockRun("rent-draft"))
    XCTAssertEqual(store.agentThreadList(parent: .automation("rent-draft")).count, 2)
  }

  func testFailedRunDoesNotCreateAThread() {
    let store = PrototypeStore()
    XCTAssertFalse(store.mockRun("rent-draft"))
    XCTAssertTrue(store.agentThreadList().isEmpty)
  }

  func testMainChatSendSpawnsAThreadOnlyForComplexRequests() {
    let store = PrototypeStore()
    XCTAssertTrue(store.sendMainChatRequest("Số dư hiện tại là bao nhiêu?"))
    XCTAssertEqual(store.messages.count, 2)
    XCTAssertTrue(store.agentThreadList().isEmpty)
    XCTAssertTrue(
      store.sendMainChatRequest(
        "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch."))
    XCTAssertEqual(store.agentThreadList(parent: .mainChat).count, 1)
    XCTAssertEqual(
      store.messages.filter { if case .user = $0.content { true } else { false } }.count, 2)
  }

  func testMainChatSendUsesAProvidedAssessment() {
    let store = PrototypeStore()
    let simple = ComplexityClassifier.assess(prompt: "Số dư hiện tại là bao nhiêu?")
    XCTAssertTrue(store.sendMainChatRequest("Số dư hiện tại là bao nhiêu?", assessment: simple))
    XCTAssertTrue(store.agentThreadList().isEmpty)
    let complex = ComplexityClassifier.assess(
      prompt: "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch.")
    XCTAssertTrue(
      store.sendMainChatRequest(
        "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch.",
        assessment: complex))
    XCTAssertEqual(store.agentThreadList(parent: .mainChat).count, 1)
  }
}
