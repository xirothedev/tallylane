import Foundation

/// One retained memory. Origin is provenance and never changes; the user can edit,
/// disable or delete a generated entry.
public struct MemoryEntry: Identifiable, Equatable, Sendable {
  public enum Origin: String, Equatable, Sendable {
    case model
    case user
  }

  public let id: String
  public var content: String
  public let origin: Origin
  public var confirmedByUser: Bool
  public var sourceIDs: [String]
  public let createdAt: Date
  public var updatedAt: Date
  public var isEnabled: Bool
}

/// Memory is generated automatically from conversations and stays user-editable.
/// A generated entry is never authority for a financial fact or an approval.
public struct MemoryStore {
  public struct ConsolidationReport: Equatable, Sendable {
    public let merged: Int
    public let remaining: Int
  }

  public struct ForgetReport: Equatable, Sendable {
    public let deleted: Bool
    /// The sources stay unless the user also deletes them, so the entry could come back.
    public let regenerableFromSources: Bool
  }

  public private(set) var entries: [MemoryEntry] = []
  public private(set) var isRememberingEnabled = true

  public init() {}

  public var active: [MemoryEntry] {
    entries.filter(\.isEnabled)
  }

  /// What retrieval may use now: disabled entries and a paused remembering are excluded.
  public var retrievable: [MemoryEntry] {
    isRememberingEnabled ? active : []
  }

  /// Pauses generation and retrieval. Entries stay until the user deletes them.
  public mutating func setRememberingEnabled(_ enabled: Bool) {
    isRememberingEnabled = enabled
  }

  public func entry(_ id: String) -> MemoryEntry? {
    entries.first { $0.id == id }
  }

  @discardableResult
  public mutating func generate(_ content: String, sourceIDs: [String], at time: Date) -> String? {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard isRememberingEnabled, !trimmed.isEmpty else { return nil }
    let entry = MemoryEntry(
      id: UUID().uuidString, content: String(trimmed.prefix(500)), origin: .model,
      confirmedByUser: false, sourceIDs: sourceIDs, createdAt: time, updatedAt: time,
      isEnabled: true)
    entries.append(entry)
    return entry.id
  }

  @discardableResult
  public mutating func edit(_ id: String, content: String, at time: Date) -> Bool {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let index = entries.firstIndex(where: { $0.id == id }) else {
      return false
    }
    entries[index].content = String(trimmed.prefix(500))
    entries[index].confirmedByUser = true
    entries[index].updatedAt = time
    return true
  }

  @discardableResult
  public mutating func setEnabled(_ enabled: Bool, id: String) -> Bool {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
    entries[index].isEnabled = enabled
    return true
  }

  @discardableResult
  public mutating func delete(_ id: String) -> Bool {
    let before = entries.count
    entries.removeAll { $0.id == id }
    return entries.count < before
  }

  /// Deletes an entry. No suppression rule is stored, so the report says when
  /// remaining sources could regenerate it and the user can delete those too.
  @discardableResult
  public mutating func forget(_ id: String) -> ForgetReport? {
    guard let entry = entry(id) else { return nil }
    delete(id)
    return ForgetReport(deleted: true, regenerableFromSources: !entry.sourceIDs.isEmpty)
  }

  /// Deletes entries derived from deleted conversations. Independently sourced
  /// entries stay. Without `includingMemory`, deleting history keeps memory.
  @discardableResult
  public mutating func deleteDerived(from sourceIDs: Set<String>, includingMemory: Bool = true)
    -> Int
  {
    guard includingMemory else { return 0 }
    let before = entries.count
    entries.removeAll { !Set($0.sourceIDs).isDisjoint(with: sourceIDs) }
    return before - entries.count
  }

  /// Deterministic dreaming step: exact duplicates collapse into the oldest entry
  /// with every source kept. Contradictions need model review and are not decided here.
  @discardableResult
  public mutating func consolidate(at time: Date) -> ConsolidationReport {
    var kept: [MemoryEntry] = []
    var indexByContent: [String: Int] = [:]
    var merged = 0
    for entry in entries.sorted(by: { $0.createdAt < $1.createdAt }) {
      let key = entry.content.lowercased()
      if let index = indexByContent[key] {
        kept[index].sourceIDs = Array(Set(kept[index].sourceIDs + entry.sourceIDs)).sorted()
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
