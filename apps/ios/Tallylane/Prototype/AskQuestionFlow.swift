import Foundation

/// Chat Question.
public struct ChatQuestion {
  /// Whether the question accepts one answer or several.
  public enum Mode {
    /// Accept exactly one option.
    case single
    /// Accept more than one option.
    case multiple
  }

  /// Option.
  public struct Option {
    /// Stable identifier.
    public let id: String
    /// Label.
    public let label: String
    /// Note.
    public let note: String

    /// Creates a value.
    public init(id: String, label: String, note: String) {
      self.id = id
      self.label = label
      self.note = note
    }
  }

  /// Stable identifier.
  public let id: String
  /// Prompt.
  public let prompt: String
  /// Mode.
  public let mode: Mode
  /// Options.
  public let options: [Option]

  /// Creates a value.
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

/// Ask Question Flow.
public struct AskQuestionFlow {
  /// Answer.
  public struct Answer {
    /// Question.
    public let question: String
    /// Answers.
    public let answers: [String]
  }

  private let questions: [ChatQuestion]
  private var selected: [String: Set<String>] = [:]
  private var custom: [String: String] = [:]
  private var currentIndex = 0
  private var isClosed = false

  /// Current Question.
  public var currentQuestion: ChatQuestion { questions[currentIndex] }
  /// Position.
  public var position: Int { currentIndex + 1 }
  /// Question Count.
  public var questionCount: Int { questions.count }
  /// Selected Option IDs.
  public var selectedOptionIDs: Set<String> { selected[currentQuestion.id, default: []] }
  /// Custom Answer.
  public var customAnswer: String { custom[currentQuestion.id, default: ""] }

  /// Creates a value.
  public init?(questions: [ChatQuestion]) {
    guard !questions.isEmpty, Set(questions.map(\.id)).count == questions.count else { return nil }
    self.questions = questions
  }

  /// Select.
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

  /// Set Custom Answer.
  public mutating func setCustomAnswer(_ text: String) {
    guard !isClosed else { return }
    let question = questions[currentIndex]
    custom[question.id] = text
    if question.mode == .single && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      selected[question.id] = nil
    }
  }

  /// Next.
  @discardableResult
  public mutating func next() -> Bool {
    guard !isClosed, currentIndex + 1 < questions.count else { return false }
    currentIndex += 1
    return true
  }

  /// Previous.
  @discardableResult
  public mutating func previous() -> Bool {
    guard !isClosed, currentIndex > 0 else { return false }
    currentIndex -= 1
    return true
  }

  /// Close.
  public mutating func close() {
    isClosed = true
  }

  /// Make Continuation.
  public func makeContinuation() -> AskQuestionFlow? {
    guard isClosed else { return nil }
    return AskQuestionFlow(questions: questions)
  }

  /// Submit.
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
