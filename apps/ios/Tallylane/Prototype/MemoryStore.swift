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

  public private(set) var entries: [MemoryEntry] = []

  public init() {}

  public var active: [MemoryEntry] {
    entries.filter(\.isEnabled)
  }

  public func entry(_ id: String) -> MemoryEntry? {
    entries.first { $0.id == id }
  }

  @discardableResult
  public mutating func generate(_ content: String, sourceIDs: [String], at time: Date) -> String? {
    let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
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
