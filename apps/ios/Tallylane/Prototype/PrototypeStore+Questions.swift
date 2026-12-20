import Foundation
import Observation

extension PrototypeStore {
  /// Can Continue Questions.
  public func canContinueQuestions(id: UUID) -> Bool {
    questionFlow == nil && unfinishedQuestionFlow != nil && visits.canContinue(id: id)
  }

  /// Continue Questions.
  @discardableResult
  public func continueQuestions(id: UUID, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive, canContinueQuestions(id: id),
      let flow = unfinishedQuestionFlow?.makeContinuation(), visits.consumeContinuation(id: id)
    else { return false }
    if let recap = mainSections.beginAgentActivity(at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    questionFlow = flow
    unfinishedQuestionFlow = nil
    return true
  }

  /// Questions.
  public func questions(forAutomation id: String?) -> AskQuestionFlow? {
    guard let id else { return questionFlow }
    guard item(id)?.section == .automations else { return nil }
    return automationChats[id]?.questionFlow
  }

  /// Start Questions.
  @discardableResult
  public func startQuestions(
    _ questions: [ChatQuestion], automationID: String? = nil, at time: Date = Date()
  ) -> Bool {
    guard !chatCompositionActive, let flow = AskQuestionFlow(questions: questions) else {
      return false
    }
    if let id = automationID {
      guard item(id)?.section == .automations else { return false }
      var chat = automationChats[id] ?? AutomationChat()
      guard chat.questionFlow == nil else { return false }
      if let recap = chat.sections.beginAgentActivity(at: time) {
        chat.messages.append(.init(content: .sectionRecap(recap), attachment: nil))
      }
      chat.questionFlow = flow
      automationChats[id] = chat
      return true
    }
    guard questionFlow == nil else { return false }
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
    if let recap = mainSections.beginAgentActivity(at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    questionFlow = flow
    return true
  }

  /// Select Question Option.
  @discardableResult
  public func selectQuestionOption(
    _ id: String, automationID: String? = nil, at time: Date = Date()
  ) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return false }
      let selected = chat.questionFlow?.select(optionID: id) ?? false
      if selected { chat.sections.recordActivity(at: time) }
      automationChats[automationID] = chat
      return selected
    }
    let selected = questionFlow?.select(optionID: id) ?? false
    if selected { mainSections.recordActivity(at: time) }
    return selected
  }

  /// Set Question Custom Answer.
  public func setQuestionCustomAnswer(
    _ text: String, automationID: String? = nil, at time: Date = Date()
  ) {
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return }
      guard chat.questionFlow != nil else { return }
      chat.questionFlow?.setCustomAnswer(text)
      chat.sections.recordActivity(at: time)
      automationChats[automationID] = chat
      return
    }
    guard questionFlow != nil else { return }
    questionFlow?.setCustomAnswer(text)
    mainSections.recordActivity(at: time)
  }

  /// Next Question.
  @discardableResult
  public func nextQuestion(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return false }
      let moved = chat.questionFlow?.next() ?? false
      if moved { chat.sections.recordActivity(at: time) }
      automationChats[automationID] = chat
      return moved
    }
    let moved = questionFlow?.next() ?? false
    if moved { mainSections.recordActivity(at: time) }
    return moved
  }

  /// Previous Question.
  @discardableResult
  public func previousQuestion(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return false }
      let moved = chat.questionFlow?.previous() ?? false
      if moved { chat.sections.recordActivity(at: time) }
      automationChats[automationID] = chat
      return moved
    }
    let moved = questionFlow?.previous() ?? false
    if moved { mainSections.recordActivity(at: time) }
    return moved
  }

  /// Close Questions.
  @discardableResult
  public func closeQuestions(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID],
        var flow = chat.questionFlow
      else { return false }
      flow.close()
      chat.sections.recordActivity(at: time)
      chat.questionFlow = nil
      automationChats[automationID] = chat
      return true
    }
    guard var flow = questionFlow else { return false }
    flow.close()
    mainSections.recordActivity(at: time)
    visits.markUnfinished(at: time)
    unfinishedQuestionFlow = flow
    questionFlow = nil
    return true
  }

  /// Submit Questions.
  @discardableResult
  public func submitQuestions(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID],
        let answers = chat.questionFlow?.submit()
      else { return false }
      if let recap = chat.sections.recordExchange(questionSummary(answers), at: time) {
        chat.messages.append(.init(content: .sectionRecap(recap), attachment: nil))
      }
      chat.messages.append(.init(content: .questionAnswers(answers), attachment: nil))
      chat.messages.append(.init(content: .automationReply, attachment: nil))
      chat.questionFlow = nil
      automationChats[automationID] = chat
      return true
    }
    guard let answers = questionFlow?.submit() else { return false }
    if let recap = mainSections.recordExchange(questionSummary(answers), at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .questionAnswers(answers), attachment: nil))
    messages.append(.init(content: .sampleReply, attachment: nil))
    questionFlow = nil
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
    return true
  }

  func questionSummary(_ answers: [AskQuestionFlow.Answer]) -> String {
    answers.map { "\($0.question): \($0.answers.joined(separator: ", "))" }
      .joined(separator: "\n")
  }
}
