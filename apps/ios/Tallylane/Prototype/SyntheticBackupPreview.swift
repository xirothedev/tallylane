#if DEBUG
  import Foundation

  /// Compares fixture identifiers only.
  ///
  /// It neither reads a backup nor restores, uploads, deletes, merges, authenticates, or verifies
  /// actual content.
  enum SyntheticBackupPreview {
    enum Error: Swift.Error, Equatable {
      case accountMismatch, duplicateID, invalidVersion, contradictoryDeletion, inconsistentState
    }

    struct Record: Equatable {
      let id: UUID
      let version: Int64
    }

    enum Kind: Equatable {
      case sameVersionUnverified, conflictingVersions, backupOnlyUnknownHistory,
        backupMatchesKnownDeletion, localOnly
    }

    struct Item: Equatable {
      let id: UUID
      let kind: Kind
      let localVersion: Int64?
      let backupVersion: Int64?
    }

    /// Account IDs, versions, and deletion evidence are caller-provided fixture assertions.
    ///
    /// A matching version does not prove that content matches.
    static func compare(
      localAccount: UUID, backupAccount: UUID, local: [Record], backup: [Record],
      knownDeleted: Set<UUID>
    ) throws -> [Item] {
      guard localAccount == backupAccount else { throw Error.accountMismatch }
      guard Set(local.map(\.id)).count == local.count,
        Set(backup.map(\.id)).count == backup.count
      else { throw Error.duplicateID }
      guard (local + backup).allSatisfy({ $0.version > 0 }) else { throw Error.invalidVersion }
      guard Set(local.map(\.id)).isDisjoint(with: knownDeleted) else {
        throw Error.contradictoryDeletion
      }
      let localByID = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0.version) })
      let backupByID = Dictionary(uniqueKeysWithValues: backup.map { ($0.id, $0.version) })
      let ids = Set(localByID.keys).union(backupByID.keys).sorted { $0.uuidString < $1.uuidString }
      return try ids.map { id in
        let localVersion = localByID[id]
        let backupVersion = backupByID[id]
        let kind: Kind
        switch (localVersion, backupVersion) {
        case (let local?, let backup?):
          kind = local == backup ? .sameVersionUnverified : .conflictingVersions
        case (nil, .some):
          kind = knownDeleted.contains(id) ? .backupMatchesKnownDeletion : .backupOnlyUnknownHistory
        case (.some, nil):
          kind = .localOnly
        case (nil, nil):
          throw Error.inconsistentState
        }
        return Item(
          id: id, kind: kind, localVersion: localVersion, backupVersion: backupVersion)
      }
    }
  }
#endif
