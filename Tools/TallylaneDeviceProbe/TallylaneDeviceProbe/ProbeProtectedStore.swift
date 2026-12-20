#if os(iOS) && DEBUG
  import Foundation
  import GRDB

  /// A synthetic-only adapter.
  ///
  /// Validation before and after an operation cannot establish protection of transient sidecars or
  /// prevent filesystem races.
  nonisolated final class ProbeProtectedStore: @unchecked Sendable {
    enum AccessError: Error { case unavailable }
    private let store: ProbeStore
    private let validate: @Sendable () throws -> Void

    private init(root: URL, id: UUID, store: ProbeStore) {
      self.store = store
      self.validate = { _ = try ProbeRunLocation.validate(in: root, id: id) }
    }

    /// Test-only seam.
    ///
    /// Never use it to open real or diagnostic app data.
    init(testing store: ProbeStore, validate: @escaping @Sendable () throws -> Void) {
      self.store = store
      self.validate = validate
    }

    static func create(in root: URL, id: UUID = UUID()) throws -> ProbeProtectedStore {
      do {
        let path = try ProbeRunLocation.create(in: root, id: id)
        let store = try ProbeStore(queue: DatabaseQueue(path: path.path), create: true)
        _ = try ProbeRunLocation.validate(in: root, id: id)
        return ProbeProtectedStore(root: root, id: id, store: store)
      } catch { throw AccessError.unavailable }
    }

    static func open(in root: URL, id: UUID) throws -> ProbeProtectedStore {
      do {
        let path = try ProbeRunLocation.validate(in: root, id: id)
        // Reject an unexpected schema before opening a writable connection.
        // This is not a race-safe filesystem boundary; WAL/SHM lifecycle and
        // replacement between checks still require separate verification.
        do {
          var configuration = Configuration()
          configuration.readonly = true
          let queue = try DatabaseQueue(path: path.path, configuration: configuration)
          _ = try ProbeStore(queue: queue, create: false)
        }
        _ = try ProbeRunLocation.validate(in: root, id: id)
        let store = try ProbeStore(queue: DatabaseQueue(path: path.path), create: false)
        _ = try ProbeRunLocation.validate(in: root, id: id)
        return ProbeProtectedStore(root: root, id: id, store: store)
      } catch { throw AccessError.unavailable }
    }

    func stage(_ occurrence: UUID) throws -> Bool {
      try checked { try store.stage(occurrence) }
    }

    func staged() throws -> UUID? {
      try checked { try store.staged() }
    }

    func result(for occurrence: UUID) throws -> Int64? {
      try checked { try store.result(for: occurrence) }
    }

    func snapshot() throws -> ProbeStore.Snapshot {
      try checked { try store.snapshot() }
    }

    func recordInvocation(_ invocation: ProbeStore.Invocation) throws -> Bool {
      try checked { try store.recordInvocation(invocation) }
    }

    func invocations() throws -> [ProbeStore.Invocation] {
      try checked { try store.invocations() }
    }

    func complete(_ occurrence: UUID, marker: Int64) throws -> ProbeStore.WriteResult {
      try checked { try store.completeStaged(occurrence, marker: marker) }
    }

    private func checked<T>(_ operation: () throws -> T) throws -> T {
      do {
        try validate()
        let result = try operation()
        // If this fails after commit, callers must treat the outcome as unknown.
        try validate()
        return result
      } catch { throw AccessError.unavailable }
    }
  }
#endif
