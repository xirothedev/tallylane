/// Session-only scheduling state for the main conversation's synthetic triggers.
public struct ConversationQueue {
  public struct Item: Equatable {
    public let id: String
    public let group: String
  }

  private var items: [Item] = []
  private var activeGroup: String?
  public var queuedItems: [Item] { items }

  public init() {}

  @discardableResult
  public mutating func enqueue(id: String, group: String) -> Bool {
    guard !id.isEmpty, !group.isEmpty, !items.contains(where: { $0.id == id }) else { return false }
    items.append(Item(id: id, group: group))
    return true
  }

  @discardableResult
  public mutating func beginWork(group: String) -> Bool {
    guard !group.isEmpty, activeGroup == nil else { return false }
    activeGroup = group
    return true
  }

  @discardableResult
  public mutating func finishWork(group: String) -> Bool {
    guard activeGroup == group else { return false }
    activeGroup = nil
    return true
  }

  public mutating func resolve(id: String) {
    items.removeAll { $0.id == id }
  }

  public func nextReady() -> Item? {
    guard activeGroup == nil else { return nil }
    return items.first
  }
}
