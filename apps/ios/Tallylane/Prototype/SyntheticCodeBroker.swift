import Foundation

/// A synthetic-only capability boundary.
///
/// It does not execute scripts or access app data.
public struct SyntheticCodeBroker {
  /// A synthetic capability the broker may grant.
  public enum Tool: Hashable, Sendable {
    case list, sum, showTotal
  }

  /// Record.
  public struct Record: Equatable, Sendable {
    /// Stable identifier.
    public let id: String
    /// Amount.
    public let amount: Int

    /// Creates a value.
    public init(id: String, amount: Int) {
      self.id = id
      self.amount = amount
    }
  }

  /// Total Component.
  public struct TotalComponent: Equatable, Sendable {
    /// Total.
    public let total: Int
    /// Source IDs.
    public let sourceIDs: [String]
  }

  /// Request.
  public enum Request: Sendable {
    case list
    case sum(ids: [String])
    case showTotal
  }

  /// Result.
  public enum Result: Equatable, Sendable {
    case records([Record])
    case total(Int)
    case component(TotalComponent)
  }

  /// Failure.
  public enum Failure: Error, Equatable {
    case notAuthorized, invalidArguments, budgetExceeded
  }

  private static let records = [Record(id: "a", amount: 120), Record(id: "b", amount: 80)]
  private let grants: Set<Tool>
  private var callsLeft: Int
  private var lastTotal: TotalComponent?

  /// Creates a value.
  public init(grants: Set<Tool>, callLimit: Int) {
    self.grants = grants
    callsLeft = max(0, callLimit)
  }

  /// Call.
  public mutating func call(_ request: Request) throws -> Result {
    guard callsLeft > 0 else { throw Failure.budgetExceeded }
    callsLeft -= 1
    switch request {
    case .list:
      guard grants.contains(.list) else { throw Failure.notAuthorized }
      return .records(Self.records)
    case .sum(let ids):
      lastTotal = nil
      guard grants.contains(.sum) else { throw Failure.notAuthorized }
      guard !ids.isEmpty, ids.count <= Self.records.count, Set(ids).count == ids.count else {
        throw Failure.invalidArguments
      }
      let records = Self.records.filter { ids.contains($0.id) }
      guard records.count == ids.count else { throw Failure.invalidArguments }
      let total = records.reduce(0) { $0 + $1.amount }
      lastTotal = TotalComponent(total: total, sourceIDs: ids)
      return .total(total)
    case .showTotal:
      guard grants.contains(.showTotal) else { throw Failure.notAuthorized }
      guard let lastTotal else { throw Failure.invalidArguments }
      return .component(lastTotal)
    }
  }
}
