import Foundation

public struct ChatQuestion {
  public enum Mode {
    case single, multiple
  }

  public struct Option {
    public let id: String
    public let label: String
    public let note: String

    public init(id: String, label: String, note: String) {
      self.id = id
      self.label = label
      self.note = note
    }
  }

  public let id: String
  public let prompt: String
  public let mode: Mode
  public let options: [Option]

  public init?(id: String, prompt: String, mode: Mode, options: [Option]) {
    guard !id.isEmpty, !prompt.isEmpty, (2...3).contains(options.count),
      Set(options.map(\.id)).count == options.count,
      options.allSatisfy({ !$0.id.isEmpty && !$0.label.isEmpty && !$0.note.isEmpty })
    else { return nil }
    self.id = id
    self.prompt = prompt
    self.mode = mode
    self.options = options
  }
}

public struct AskQuestionFlow {
  public struct Answer {
    public let question: String
    public let answers: [String]
  }

  private let questions: [ChatQuestion]
  private var selected: [String: Set<String>] = [:]
  private var custom: [String: String] = [:]
  private var currentIndex = 0
  private var isClosed = false

  public var currentQuestion: ChatQuestion { questions[currentIndex] }
  public var position: Int { currentIndex + 1 }
  public var questionCount: Int { questions.count }
  public var selectedOptionIDs: Set<String> { selected[currentQuestion.id, default: []] }
  public var customAnswer: String { custom[currentQuestion.id, default: ""] }

  public init?(questions: [ChatQuestion]) {
    guard !questions.isEmpty, Set(questions.map(\.id)).count == questions.count else { return nil }
    self.questions = questions
  }

  @discardableResult
  public mutating func select(optionID: String) -> Bool {
    guard !isClosed else { return false }
    let question = questions[currentIndex]
    guard question.options.contains(where: { $0.id == optionID }) else { return false }
    switch question.mode {
    case .single:
      selected[question.id] = [optionID]
      custom[question.id] = nil
    case .multiple:
      if selected[question.id, default: []].contains(optionID) {
        selected[question.id, default: []].remove(optionID)
      } else {
        selected[question.id, default: []].insert(optionID)
      }
    }
    return true
  }

  public mutating func setCustomAnswer(_ text: String) {
    guard !isClosed else { return }
    let question = questions[currentIndex]
    custom[question.id] = text
    if question.mode == .single && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      selected[question.id] = nil
    }
  }

  @discardableResult
  public mutating func next() -> Bool {
    guard !isClosed, currentIndex + 1 < questions.count else { return false }
    currentIndex += 1
    return true
  }

  @discardableResult
  public mutating func previous() -> Bool {
    guard !isClosed, currentIndex > 0 else { return false }
    currentIndex -= 1
    return true
  }

  public mutating func close() {
    isClosed = true
  }

  public func makeContinuation() -> AskQuestionFlow? {
    guard isClosed else { return nil }
    return AskQuestionFlow(questions: questions)
  }

  public func submit() -> [Answer]? {
    guard !isClosed else { return nil }
    var result: [Answer] = []
    for question in questions {
      var values = question.options.filter { selected[question.id, default: []].contains($0.id) }
        .map(\.label)
      let text = custom[question.id, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
      if !text.isEmpty { values.append(text) }
      guard !values.isEmpty else { return nil }
      result.append(Answer(question: question.prompt, answers: values))
    }
    return result
  }
}
