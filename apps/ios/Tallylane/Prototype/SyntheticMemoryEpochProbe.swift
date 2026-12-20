#if DEBUG
  import Foundation

  /// In-memory race experiment using random fixture IDs only.
  ///
  /// It stores no memory content and does not run a model, schedule work, or publish results.
  actor SyntheticMemoryEpochProbe {
    struct Source: Hashable, Sendable {
      let id: UUID
      let version: Int64
    }

    struct Attempt: Equatable, Sendable {
      fileprivate let account: UUID
      fileprivate let epoch: UUID
      fileprivate let token: UUID
      fileprivate let sources: [Source]
    }

    enum Start: Equatable, Sendable {
      case inactive, invalidSources
      case started(Attempt)
    }

    private var account: UUID?
    private var epoch = UUID()
    private var sources: [UUID: Int64] = [:]
    private var pending: Set<UUID> = []
    private var completed: Set<UUID> = []

    /// A failed account activation leaves the experiment inactive.
    func activate(account: UUID, sources: [Source]) -> Bool {
      disable()
      guard Self.valid(sources) else { return false }
      self.account = account
      self.sources = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0.version) })
      return true
    }

    /// This only invalidates fixture attempts; it is not a user memory setting.
    func disable() {
      account = nil
      sources = [:]
      invalidate()
    }

    /// A deletion, permission change, or correction can invalidate old work.
    func invalidate() {
      epoch = UUID()
      pending.removeAll()
    }

    /// Source edits invalidate all in-flight fixture attempts, even if the supplied version is
    /// later changed back to the previous value.
    func changeSource(_ id: UUID, version: Int64?) {
      invalidate()
      if let version, version > 0 {
        sources[id] = version
      } else {
        sources.removeValue(forKey: id)
      }
    }

    func start(sources requested: [Source]) -> Start {
      guard let account else { return .inactive }
      guard Self.valid(requested), requested.allSatisfy({ sources[$0.id] == $0.version }) else {
        return .invalidSources
      }
      let attempt = Attempt(account: account, epoch: epoch, token: UUID(), sources: requested)
      pending.insert(attempt.token)
      return .started(attempt)
    }

    /// Simulates an atomic acceptance inside this actor only.
    ///
    /// A real model or database write would require its own atomic cross-boundary validation.
    func complete(_ attempt: Attempt) -> Bool {
      guard account == attempt.account, epoch == attempt.epoch,
        pending.contains(attempt.token),
        attempt.sources.allSatisfy({ sources[$0.id] == $0.version })
      else { return false }
      pending.remove(attempt.token)
      return completed.insert(attempt.token).inserted
    }

    func completedCount() -> Int { completed.count }

    private static func valid(_ sources: [Source]) -> Bool {
      !sources.isEmpty && sources.allSatisfy { $0.version > 0 }
        && Set(sources.map(\.id)).count == sources.count
    }
  }
#endif
