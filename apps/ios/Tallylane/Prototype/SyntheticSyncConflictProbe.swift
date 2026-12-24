#if DEBUG
  import Foundation

  /// Compares fixture change categories only.
  ///
  /// It stores no transaction content and does not synchronize, delete, merge, authenticate, or
  /// access a provider.
  enum SyntheticSyncConflictProbe {
    enum Error: Swift.Error, Equatable { case accountMismatch }

    enum Change: CaseIterable {
      case unchanged, edited, deleted
    }

    enum Outcome: Equatable {
      case unchanged, inspectLocalEdit, inspectRemoteEdit, preserveBothForReview,
        deletionPending, deletionWithConflictNotice
    }

    /// Account IDs and change categories are caller-provided fixture assertions, not verified
    /// identity, source state, delivery, or deletion evidence.
    static func classify(
      localAccount: UUID, remoteAccount: UUID, local: Change, remote: Change
    ) throws -> Outcome {
      guard localAccount == remoteAccount else { throw Error.accountMismatch }
      switch (local, remote) {
      case (.deleted, .edited), (.edited, .deleted):
        return .deletionWithConflictNotice
      case (.deleted, _), (_, .deleted):
        return .deletionPending
      case (.edited, .edited):
        return .preserveBothForReview
      case (.edited, .unchanged):
        return .inspectLocalEdit
      case (.unchanged, .edited):
        return .inspectRemoteEdit
      case (.unchanged, .unchanged):
        return .unchanged
      }
    }
  }
#endif
