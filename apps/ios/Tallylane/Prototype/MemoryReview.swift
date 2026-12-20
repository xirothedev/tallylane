import Foundation

/// One bounded view of a memory for the dreaming model.
///
/// It carries provenance, never authority.
public struct MemoryEntrySnapshot: Equatable, Sendable {
  /// Stable identifier of the memory entry.
  public let id: String
  /// Content.
  public let content: String
  /// Confirmed By User.
  public let confirmedByUser: Bool

  /// Creates a value.
  public init(id: String, content: String, confirmedByUser: Bool) {
    self.id = id
    self.content = content
    self.confirmedByUser = confirmedByUser
  }
}

/// Memory Review Request.
public struct MemoryReviewRequest: Equatable, Sendable {
  /// Maximum Entries .
  public static let maximumEntries = 50
  /// Content Limit .
  public static let contentLimit = 200

  /// Entries.
  public let entries: [MemoryEntrySnapshot]

  /// Creates a value.
  public init(entries: [MemoryEntrySnapshot]) {
    self.entries = Array(entries.prefix(Self.maximumEntries))
  }

  /// The instructions and data for the dreaming model.
  ///
  /// The reply is parsed, never trusted.
  public var promptText: String {
    let header = """
      Compare these memories about one user. Decide for each relevant pair:
      - distinct: different facts, keep both.
      - merge: the same fact in different words, keep one.
      - contradiction: they cannot both be true, keep both and report it.
      Never remove a memory that the user confirmed.
      Return JSON only: {"decisions":[{"kind":"merge","keep":"<id>","remove":"<id>"},      \
      {"kind":"contradiction","keep":"<id>","other":"<id>","summary":"..."},      \
      {"kind":"distinct","ids":["<id>","<id>"]}]}
      Memories:
      """
    let lines = entries.map { entry in
      let source = entry.confirmedByUser ? "user-confirmed" : "model"
      let content = String(entry.content.prefix(Self.contentLimit))
      return "- \(entry.id) [\(source)]: \(content)"
    }
    return ([header] + lines).joined(separator: "\n")
  }
}

/// A proposed comparison result.
///
/// It describes a relation; it never deletes anything itself.
public enum MemoryReviewDecision: Equatable, Sendable {
  case distinct(ids: [String])
  case merge(keep: String, remove: String)
  case contradiction(keep: String, other: String, summary: String)
}

/// Memory Reviewing.
public protocol MemoryReviewing: Sendable {
  func review(_ request: MemoryReviewRequest) throws -> [MemoryReviewDecision]
}

/// Memory Contradiction.
public struct MemoryContradiction: Equatable, Sendable {
  /// Ids.
  public let ids: [String]
  /// Summary.
  public let summary: String

  /// Creates a value.
  public init(ids: [String], summary: String) {
    self.ids = ids
    self.summary = summary
  }
}

/// Dreaming Report.
public struct DreamingReport: Equatable, Sendable {
  /// Consolidated.
  public let consolidated: Int
  /// Merged.
  public let merged: Int
  /// Contradictions.
  public let contradictions: [MemoryContradiction]
}

/// Validates model output before anything acts on it.
///
/// Unknown or self-referential ids are dropped.
public enum MemoryReviewParser {
  /// Contradiction summaries come from the model; they are bounded before display.
  public static let summaryLimit = 200

  /// Decisions.
  public static func decisions(from data: Data, knownIDs: Set<String>) -> [MemoryReviewDecision] {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let raw = object["decisions"] as? [[String: Any]]
    else { return [] }
    var result: [MemoryReviewDecision] = []
    for item in raw {
      guard let kind = item["kind"] as? String else { continue }
      switch kind {
      case "merge":
        guard let keep = item["keep"] as? String, let remove = item["remove"] as? String,
          keep != remove, knownIDs.contains(keep), knownIDs.contains(remove)
        else { continue }
        result.append(.merge(keep: keep, remove: remove))
      case "contradiction":
        guard let keep = item["keep"] as? String, let other = item["other"] as? String,
          keep != other, knownIDs.contains(keep), knownIDs.contains(other),
          let summary = item["summary"] as? String
        else { continue }
        result.append(
          .contradiction(keep: keep, other: other, summary: String(summary.prefix(summaryLimit))))
      case "distinct":
        guard let ids = item["ids"] as? [String], ids.count >= 2, ids.allSatisfy(knownIDs.contains)
        else { continue }
        result.append(.distinct(ids: ids))
      default:
        continue
      }
    }
    return result
  }
}
