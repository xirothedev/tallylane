import Foundation

/// The day marker may be stored separately; unfinished work is session-only.
public struct ChatVisitPolicy {
  /// Why a chat greeting is being offered.
  public enum GreetingKind: Equatable {
    /// The greeting marks a new day.
    case day
    /// The greeting resumes unfinished work.
    case unfinished
    /// The greeting both marks a new day and resumes unfinished work.
    case dayAndUnfinished
  }

  /// Greeting.
  public struct Greeting: Equatable {
    /// Kind.
    public let kind: GreetingKind
    /// Continuation ID.
    public let continuationID: UUID?
  }

  private struct Unfinished {
    let id: UUID
    let closedAt: Date
    var offered = false
  }

  /// Last Greeting.
  public private(set) var lastGreeting: Date?
  private var unfinished: Unfinished?

  /// Creates a value.
  public init(lastGreeting: Date? = nil) {
    self.lastGreeting = lastGreeting
  }

  /// Restore Last Greeting.
  public mutating func restoreLastGreeting(_ time: Date) {
    if let lastGreeting {
      if time > lastGreeting { self.lastGreeting = time }
    } else {
      lastGreeting = time
    }
  }

  /// Clear Unfinished.
  public mutating func clearUnfinished() { unfinished = nil }

  /// Mark Unfinished.
  @discardableResult
  public mutating func markUnfinished(at time: Date) -> UUID {
    let id = UUID()
    unfinished = Unfinished(id: id, closedAt: time)
    return id
  }

  /// Visit.
  public mutating func visit(at time: Date, calendar: Calendar) -> Greeting? {
    let newDay = lastGreeting.map { !calendar.isDate($0, inSameDayAs: time) } ?? true
    var continuationID: UUID?
    if var item = unfinished, !item.offered, time.timeIntervalSince(item.closedAt) >= 30 * 60 {
      item.offered = true
      unfinished = item
      continuationID = item.id
    }
    if newDay { lastGreeting = time }
    switch (newDay, continuationID) {
    case (false, nil): return nil
    case (true, nil): return Greeting(kind: .day, continuationID: nil)
    case (false, let id?): return Greeting(kind: .unfinished, continuationID: id)
    case (true, let id?): return Greeting(kind: .dayAndUnfinished, continuationID: id)
    }
  }

  /// Can Continue.
  public func canContinue(id: UUID) -> Bool {
    unfinished?.id == id && unfinished?.offered == true
  }

  /// Consume Continuation.
  public mutating func consumeContinuation(id: UUID) -> Bool {
    guard canContinue(id: id) else { return false }
    unfinished = nil
    return true
  }
}
