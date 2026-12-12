import Foundation

extension PrototypeInboxItem {
  /// Stable identity for in-place updates: the kind plus the sorted sources.
  /// A finding family that carries a period adds it when that field exists.
  public var identityKey: String {
    ([kind.rawValue] + sourceIDs.sorted()).joined(separator: "|")
  }
}

public enum InboxOrdering {
  /// Actionable items first, then unread, then read; newest first inside each group.
  /// Read state never resolves an item, so a read item stays until its outcome changes.
  public static func ordered(_ items: [PrototypeInboxItem]) -> [PrototypeInboxItem] {
    items.sorted { left, right in
      let leftActionable = left.outcome == .pending
      let rightActionable = right.outcome == .pending
      if leftActionable != rightActionable { return leftActionable }
      if left.isRead != right.isRead { return !left.isRead }
      return (left.publishedAt ?? .distantPast) > (right.publishedAt ?? .distantPast)
    }
  }
}
