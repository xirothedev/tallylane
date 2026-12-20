/// Scheduling state for the main conversation's synthetic triggers.
///
/// ADR 0011 requires it to survive a restart, so it is Codable; the prototype store still holds it
/// in memory.
public struct ConversationQueue: Codable {
  /// Delivery class from ADR 0011.
  ///
  /// Urgent waits first but never interrupts active work.
  public enum Priority: Int, Comparable, Sendable, Codable {
    case progress = 0
    case normal = 1
    case urgent = 2

    /// <.
    public static func < (left: Priority, right: Priority) -> Bool {
      left.rawValue < right.rawValue
    }
  }

  /// Item.
  public struct Item: Equatable, Codable {
    /// Stable identifier.
    public let id: String
    /// Group.
    public let group: String
    /// Priority.
    public let priority: Priority
  }

  private var items: [Item] = []
  private var activeGroup: String?
  /// Queued Items.
  public var queuedItems: [Item] { items }

  /// Creates a value.
  public init() {}

  /// Enqueue.
  @discardableResult
  public mutating func enqueue(id: String, group: String, priority: Priority = .normal) -> Bool {
    guard !id.isEmpty, !group.isEmpty, !items.contains(where: { $0.id == id }) else { return false }
    let item = Item(id: id, group: group, priority: priority)
    let index = items.lastIndex(where: { $0.priority >= priority }).map { $0 + 1 } ?? 0
    items.insert(item, at: index)
    return true
  }

  /// Drops triggers whose underlying finding no longer applies.
  ///
  /// Opening or reading an item is not resolution; the caller rechecks the condition.
  public mutating func discardResolved(_ isResolved: (Item) -> Bool) {
    items.removeAll(where: isResolved)
  }

  /// Begin Work.
  @discardableResult
  public mutating func beginWork(group: String) -> Bool {
    guard !group.isEmpty, activeGroup == nil else { return false }
    activeGroup = group
    return true
  }

  /// Finish Work.
  @discardableResult
  public mutating func finishWork(group: String) -> Bool {
    guard activeGroup == group else { return false }
    activeGroup = nil
    return true
  }

  /// Resolve.
  public mutating func resolve(id: String) {
    items.removeAll { $0.id == id }
  }

  /// Next Ready.
  public func nextReady() -> Item? {
    guard activeGroup == nil else { return nil }
    return items.first
  }

  /// Rechecks each trigger against its finding before delivery.
  ///
  /// Stale items are dropped, because a queued trigger that no longer applies must not be
  /// processed.
  public mutating func nextReady(rechecking isApplicable: (Item) -> Bool) -> Item? {
    discardResolved { !isApplicable($0) }
    return nextReady()
  }
}
