import Foundation

/// One retained memory.
///
/// Origin is provenance and never changes; the user can edit, disable or delete a generated entry.
public struct MemoryEntry: Identifiable, Equatable, Sendable {
  /// Whether the entry was generated or written by the user.
  public enum Origin: String, Equatable, Sendable {
    case model
    case user
  }

  /// Content Limit .
  public static let contentLimit = 500

  /// Stable identifier.
  public let id: String
  /// Content.
  public var content: String
  /// Origin.
  public let origin: Origin
  /// Confirmed By User.
  public var confirmedByUser: Bool
  /// Source IDs.
  public var sourceIDs: [String]
  /// Created At.
  public let createdAt: Date
  /// Updated At.
  public var updatedAt: Date
  /// Is Enabled.
  public var isEnabled: Bool
}

/// Memory is generated automatically from conversations and stays user-editable.
///
/// A generated entry is never authority for a financial fact or an approval.
public struct MemoryStore {
  /// Counts from one deterministic consolidation pass.
  public struct ConsolidationReport: Equatable, Sendable {
    /// Merged.
    public let merged: Int
    /// Remaining.
    public let remaining: Int
  }

  /// Forget Report.
  public struct ForgetReport: Equatable, Sendable {
    /// Deleted.
    public let deleted: Bool
    /// The sources stay unless the user also deletes them, so the entry could come back.
    public let regenerableFromSources: Bool
  }

  /// Entries.
  public private(set) var entries: [MemoryEntry] = []
  /// Is Remembering Enabled .
  public private(set) var isRememberingEnabled = true

  /// Creates a value.
  public init() {}

  /// Active.
  public var active: [MemoryEntry] {
    entries.filter(\.isEnabled)
  }

  /// What retrieval may use now: disabled entries and a paused remembering are excluded.
  public var retrievable: [MemoryEntry] {
    isRememberingEnabled ? active : []
  }

  /// Pauses generation and retrieval.
  ///
  /// Entries stay until the user deletes them.
  public mutating func setRememberingEnabled(_ enabled: Bool) {
    isRememberingEnabled = enabled
  }

  /// Entry.
  public func entry(_ id: String) -> MemoryEntry? {
    entries.first { $0.id == id }
  }

  /// Generate.
  @discardableResult
  public mutating func generate(_ content: String, sourceIDs: [String], at time: Date) -> String? {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard isRememberingEnabled, !trimmed.isEmpty else { return nil }
    let entry = MemoryEntry(
      id: UUID().uuidString, content: String(trimmed.prefix(MemoryEntry.contentLimit)),
      origin: .model, confirmedByUser: false, sourceIDs: sourceIDs, createdAt: time,
      updatedAt: time, isEnabled: true)
    entries.append(entry)
    return entry.id
  }

  /// Edit.
  @discardableResult
  public mutating func edit(_ id: String, content: String, at time: Date) -> Bool {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let index = entries.firstIndex(where: { $0.id == id }) else {
      return false
    }
    entries[index].content = String(trimmed.prefix(MemoryEntry.contentLimit))
    entries[index].confirmedByUser = true
    entries[index].updatedAt = time
    return true
  }

  /// Set Enabled.
  @discardableResult
  public mutating func setEnabled(_ enabled: Bool, id: String) -> Bool {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
    entries[index].isEnabled = enabled
    return true
  }

  /// Delete.
  @discardableResult
  public mutating func delete(_ id: String) -> Bool {
    let before = entries.count
    entries.removeAll { $0.id == id }
    return entries.count < before
  }

  /// Deletes an entry.
  ///
  /// No suppression rule is stored, so the report says when remaining sources could regenerate it
  /// and the user can delete those too. Pass the sources that still exist to tell regeneration from
  /// stale provenance; without it the recorded sources are assumed to remain.
  @discardableResult
  public mutating func forget(
    _ id: String, existingSourceIDs: Set<String>? = nil
  ) -> ForgetReport? {
    guard let entry = entry(id) else { return nil }
    delete(id)
    let remaining =
      existingSourceIDs.map { existing in entry.sourceIDs.filter(existing.contains) }
      ?? entry.sourceIDs
    return ForgetReport(deleted: true, regenerableFromSources: !remaining.isEmpty)
  }

  /// Deletes entries derived from deleted conversations.
  ///
  /// Independently sourced entries stay. Deleting history only keeps memory unless
  /// `includingMemory` is set.
  @discardableResult
  public mutating func deleteDerived(from sourceIDs: Set<String>, includingMemory: Bool = false)
    -> Int
  {
    guard includingMemory else { return 0 }
    let before = entries.count
    entries.removeAll { !Set($0.sourceIDs).isDisjoint(with: sourceIDs) }
    return before - entries.count
  }

  /// One dreaming pass: deterministic consolidation first, then the model's comparison proposals.
  ///
  /// A confirmed entry is never removed, and contradictions are only reported.
  @discardableResult
  public mutating func review(with reviewer: any MemoryReviewing, at time: Date) -> DreamingReport {
    let consolidation = consolidate(at: time)
    let request = MemoryReviewRequest(
      entries: entries.map {
        MemoryEntrySnapshot(id: $0.id, content: $0.content, confirmedByUser: $0.confirmedByUser)
      })
    let decisions = (try? reviewer.review(request)) ?? []
    var contradictions: [MemoryContradiction] = []
    var merged = 0
    for decision in decisions {
      switch decision {
      case .distinct:
        continue
      case .contradiction(let keep, let other, let summary):
        guard keep != other, entry(keep) != nil, entry(other) != nil else { continue }
        contradictions.append(MemoryContradiction(ids: [keep, other], summary: summary))
      case .merge(let keep, let remove):
        guard keep != remove, let kept = entry(keep), let removed = entry(remove) else { continue }
        guard !removed.confirmedByUser else {
          contradictions.append(
            MemoryContradiction(
              ids: [keep, remove],
              summary: Self.mergeRefusedSummary))
          continue
        }
        if let index = entries.firstIndex(where: { $0.id == keep }) {
          entries[index].sourceIDs = Self.mergedSourceIDs(kept.sourceIDs, removed.sourceIDs)
          entries[index].updatedAt = time
        }
        delete(remove)
        merged += 1
      }
    }
    return DreamingReport(
      consolidated: consolidation.merged, merged: merged, contradictions: contradictions)
  }

  /// Localized in the app; the portable Linux build keeps the English fallback.
  private static var mergeRefusedSummary: String {
    #if canImport(Darwin)
      String(localized: "memory.mergeRefused.confirmed")
    #else
      "Merge refused: the removed memory is user-confirmed."
    #endif
  }

  /// Every source survives a merge; the order is stable so stored values do not churn.
  private static func mergedSourceIDs(_ left: [String], _ right: [String]) -> [String] {
    Array(Set(left + right)).sorted()
  }

  /// Deterministic dreaming step: exact duplicates collapse into the oldest entry with every source
  /// kept.
  ///
  /// Contradictions need model review and are not decided here.
  @discardableResult
  public mutating func consolidate(at time: Date) -> ConsolidationReport {
    var kept: [MemoryEntry] = []
    var indexByContent: [String: Int] = [:]
    var merged = 0
    for entry in entries.sorted(by: { $0.createdAt < $1.createdAt }) {
      let key = entry.content.lowercased()
      if let index = indexByContent[key] {
        kept[index].sourceIDs = Self.mergedSourceIDs(kept[index].sourceIDs, entry.sourceIDs)
        kept[index].updatedAt = time
        merged += 1
      } else {
        indexByContent[key] = kept.count
        kept.append(entry)
      }
    }
    entries = kept
    return ConsolidationReport(merged: merged, remaining: entries.count)
  }
}
