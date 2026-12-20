import Foundation

/// Session-only extractive context for a conversation's recent user requests.
public struct ConversationSections {
  /// Recap.
  public struct Recap: Equatable {
    /// Excerpts.
    public let excerpts: [String]
    /// Omitted Earlier.
    public let omittedEarlier: Bool
  }

  private let idleInterval: TimeInterval = 30 * 60
  private var lastActivity: Date?
  private var excerpts: [String] = []
  private var omittedEarlier = false

  /// Creates a value.
  public init() {}

  /// Record Activity.
  public mutating func recordActivity(at time: Date) {
    lastActivity = max(lastActivity ?? time, time)
  }

  /// Begin Agent Activity.
  public mutating func beginAgentActivity(at time: Date) -> Recap? {
    let recap = finishIfIdle(at: time)
    recordActivity(at: time)
    return recap
  }

  private mutating func finishIfIdle(at time: Date) -> Recap? {
    guard let lastActivity, time.timeIntervalSince(lastActivity) >= idleInterval,
      !excerpts.isEmpty
    else { return nil }
    let recap = Recap(excerpts: excerpts, omittedEarlier: omittedEarlier)
    excerpts = []
    omittedEarlier = false
    return recap
  }

  /// Record Exchange.
  @discardableResult
  public mutating func recordExchange(_ text: String, at time: Date) -> Recap? {
    let request = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !request.isEmpty else { return nil }
    let recap = finishIfIdle(at: time)
    if excerpts.count == 3 {
      excerpts.removeFirst()
      omittedEarlier = true
    }
    if request.count > 160 {
      excerpts.append(String(request.prefix(160)) + "…")
      omittedEarlier = true
    } else {
      excerpts.append(request)
    }
    recordActivity(at: time)
    return recap
  }
}
