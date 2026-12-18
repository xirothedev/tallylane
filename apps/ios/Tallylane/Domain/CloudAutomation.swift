import Foundation

nonisolated struct CloudAutomationConsent: Codable, Equatable, Sendable {
  let provider: String
  let approved: Bool
}

nonisolated enum CloudAutomationInput: Encodable, Equatable, Sendable {
  case draft(locale: String, answers: [String])
  case revise(locale: String, title: String, instructions: String, request: String)

  private enum CodingKeys: String, CodingKey {
    case operation, locale, answers, title, instructions, request
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .draft(let locale, let answers):
      try container.encode("draft", forKey: .operation)
      try container.encode(locale, forKey: .locale)
      try container.encode(answers, forKey: .answers)
    case .revise(let locale, let title, let instructions, let request):
      try container.encode("revise", forKey: .operation)
      try container.encode(locale, forKey: .locale)
      try container.encode(title, forKey: .title)
      try container.encode(instructions, forKey: .instructions)
      try container.encode(request, forKey: .request)
    }
  }
}

nonisolated struct CloudAutomationRequest: Encodable, Equatable, Sendable {
  let input: CloudAutomationInput
  let consent: CloudAutomationConsent
}

nonisolated struct CloudAutomationPreview: Decodable, Equatable, Sendable {
  enum Kind: String, Decodable, Sendable {
    case question, draft
  }

  var kind: Kind?
  var question: String?
  var title: String?
  var instructions: String?

  init(
    kind: Kind? = nil,
    question: String? = nil,
    title: String? = nil,
    instructions: String? = nil
  ) {
    self.kind = kind
    self.question = question
    self.title = title
    self.instructions = instructions
  }

  /// The text a person can read, in the same order the draft fields arrive.
  var displayText: String {
    switch kind {
    case .question: question ?? ""
    case .draft, nil:
      [title, instructions].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
  }
}

nonisolated enum CloudAutomationReply: Decodable, Equatable, Sendable {
  case question(String)
  case draft(title: String, instructions: String)

  private enum CodingKeys: String, CodingKey {
    case kind, question, title, instructions
  }

  private enum Kind: String, Decodable {
    case question, draft
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    switch try container.decode(Kind.self, forKey: .kind) {
    case .question:
      self = .question(try container.decode(String.self, forKey: .question))
    case .draft:
      self = .draft(
        title: try container.decode(String.self, forKey: .title),
        instructions: try container.decode(String.self, forKey: .instructions)
      )
    }
  }
}

nonisolated enum CloudAutomationStreamEvent: Decodable, Equatable, Sendable {
  case partial(CloudAutomationPreview)
  case final(CloudAutomationReply)
  case error(code: String)

  private enum CodingKeys: String, CodingKey {
    case type, reply, code
  }

  private enum Kind: String, Decodable {
    case partial, final, error
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    switch try container.decode(Kind.self, forKey: .type) {
    case .partial:
      self = .partial(try container.decode(CloudAutomationPreview.self, forKey: .reply))
    case .final:
      self = .final(try container.decode(CloudAutomationReply.self, forKey: .reply))
    case .error:
      self = .error(code: try container.decode(String.self, forKey: .code))
    }
  }
}
