#if os(iOS) && DEBUG
  import Foundation

  /// One synthetic invocation.
  ///
  /// Loading only opens an existing registry; it never creates a run, schedules work, or opens
  /// Tallylane's container.
  actor ProbeBackgroundContext {
    enum ContextError: Error { case unavailable }
    private let attempt: UUID
    private let invokedAt: Int64
    private let load: @Sendable () throws -> ProbeProtectedStore
    private let timestamp: @Sendable () throws -> Int64
    private var store: ProbeProtectedStore?

    init(
      attempt: UUID,
      invokedAt: Int64,
      load: @escaping @Sendable () throws -> ProbeProtectedStore,
      timestamp: @escaping @Sendable () throws -> Int64
    ) {
      self.attempt = attempt
      self.invokedAt = invokedAt
      self.load = load
      self.timestamp = timestamp
    }

    static func live(attempt: UUID, invokedAt: Int64) -> ProbeBackgroundContext {
      ProbeBackgroundContext(
        attempt: attempt, invokedAt: invokedAt,
        load: {
          let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: false)
          return try ProbeRegistry.open(in: base)
        },
        timestamp: {
          let value = Date().timeIntervalSince1970
          guard value.isFinite, let seconds = Int64(exactly: value.rounded(.down)) else {
            throw ContextError.unavailable
          }
          return seconds
        })
    }

    func staged() throws -> UUID? {
      let loaded = try load()
      let occurrence = try loaded.staged()
      store = loaded
      return occurrence
    }

    func recordInvocation(_ occurrence: UUID) throws {
      guard let store else { throw ContextError.unavailable }
      let invocation = ProbeStore.Invocation(
        attempt: attempt, occurrence: occurrence, timestamp: invokedAt)
      _ = try store.recordInvocation(invocation)
    }

    func complete(_ occurrence: UUID) throws {
      guard let store else { throw ContextError.unavailable }
      _ = try store.complete(occurrence, marker: timestamp())
    }
  }
#endif
