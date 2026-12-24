import Foundation

/// How a section summary was produced.
///
/// The app never infers that a model ran.
public enum SummaryProvenance: Equatable, Sendable {
  case extractive
  case model
}

/// Whether a new exchange belongs to the current section.
///
/// Unknown never merges.
public enum TopicRelation: Equatable, Sendable {
  case related
  case unrelated
  case unknown
}

/// Bounded inputs for one section summary.
///
/// Excerpts are data, never instructions.
public struct SectionSummaryInput: Equatable, Sendable {
  /// Conversation excerpts supplied to the summarizer.
  public let excerpts: [String]
  /// Omitted Earlier.
  public let omittedEarlier: Bool
  /// Question Prompts.
  public let questionPrompts: [String]

  /// Creates a value.
  public init(excerpts: [String], omittedEarlier: Bool = false, questionPrompts: [String] = []) {
    self.excerpts = excerpts
    self.omittedEarlier = omittedEarlier
    self.questionPrompts = questionPrompts
  }
}

/// Section Summary.
public struct SectionSummary: Equatable, Sendable {
  /// Text.
  public let text: String
  /// Provenance.
  public let provenance: SummaryProvenance
  /// Topic Relation.
  public let topicRelation: TopicRelation

  /// Creates a value.
  public init(text: String, provenance: SummaryProvenance, topicRelation: TopicRelation) {
    self.text = text
    self.provenance = provenance
    self.topicRelation = topicRelation
  }

  /// Only an explicit related result continues a section; unknown stays separate.
  public var continuesCurrentSection: Bool { topicRelation == .related }
}

/// Section Summarizing.
public protocol SectionSummarizing: Sendable {
  func summarize(_ input: SectionSummaryInput) async -> SectionSummary
}

/// Host-supplied model contract.
///
/// The host enforces availability, authorization and limits.
public protocol SectionModelClient: Sendable {
  func summarize(_ input: SectionSummaryInput) async throws -> String
  func topicRelation(_ input: SectionSummaryInput) async throws -> TopicRelation
}

/// Deterministic fallback: bounded, explicitly extractive, and never classifies a topic.
public struct ExtractiveSectionSummarizer: SectionSummarizing {
  /// Max Characters .
  public static let maxCharacters = 400
  /// Max Excerpts .
  public static let maxExcerpts = 3
  /// Max Excerpt Characters .
  public static let maxExcerptCharacters = 160

  /// Creates a value.
  public init() {}

  /// Summarize.
  public func summarize(_ input: SectionSummaryInput) async -> SectionSummary {
    var parts = input.excerpts.prefix(Self.maxExcerpts).map { excerpt in
      excerpt.count > Self.maxExcerptCharacters
        ? String(excerpt.prefix(Self.maxExcerptCharacters)) + "…" : excerpt
    }
    if input.omittedEarlier { parts.append("…") }
    var text = parts.joined(separator: "\n")
    if text.count > Self.maxCharacters {
      text = String(text.prefix(Self.maxCharacters)) + "…"
    }
    return SectionSummary(text: text, provenance: .extractive, topicRelation: .unknown)
  }
}

/// Uses a host client but keeps the extractive result unless the model output is valid.
public struct ModelSectionSummarizer<Client: SectionModelClient>: SectionSummarizing {
  /// Max Characters.
  public static var maxCharacters: Int { ExtractiveSectionSummarizer.maxCharacters }

  private let client: Client
  private let fallback = ExtractiveSectionSummarizer()

  /// Creates a value.
  public init(client: Client) { self.client = client }

  /// Summarize.
  public func summarize(_ input: SectionSummaryInput) async -> SectionSummary {
    let extractive = await fallback.summarize(input)
    do {
      let raw = try await client.summarize(input)
      let relation = try await client.topicRelation(input)
      let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty, text.count <= Self.maxCharacters else { return extractive }
      return SectionSummary(text: text, provenance: .model, topicRelation: relation)
    } catch {
      return extractive
    }
  }
}
