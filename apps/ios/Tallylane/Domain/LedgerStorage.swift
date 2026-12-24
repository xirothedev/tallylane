import Darwin
import Foundation

/// Synthetic-only experiment.
///
/// Never use for real data until policy and device checks are approved.
enum LedgerStorage {
  enum OpenError: Error { case unavailable }
  static let protection = FileProtectionType.completeUntilFirstUserAuthentication
  private static let syntheticBuildEnabled: Bool = {
    #if DEBUG
      true
    #else
      false
    #endif
  }()

  static func applicationSupportRoot() throws -> URL {
    guard syntheticBuildEnabled else { throw OpenError.unavailable }
    do {
      return try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask,
        appropriateFor: nil, create: true)
    } catch {
      throw OpenError.unavailable
    }
  }

  static func openSynthetic(in root: URL) throws -> LedgerRepository {
    guard syntheticBuildEnabled else { throw OpenError.unavailable }
    do {
      let manager = FileManager.default
      let folder = root.appendingPathComponent("TallylaneLedger", isDirectory: true)
      try requireKind(root, kind: mode_t(S_IFDIR))
      let rootItems = try manager.contentsOfDirectory(atPath: root.path)
      if !rootItems.contains("TallylaneLedger") {
        // mkdir is exclusive: never replace or change a directory created by another owner.
        guard mkdir(folder.path, mode_t(S_IRWXU)) == 0 else { throw OpenError.unavailable }
        try manager.setAttributes([.protectionKey: protection], ofItemAtPath: folder.path)
        var folderURL = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        try folderURL.setResourceValues(values)
      }
      try requireKind(folder, kind: mode_t(S_IFDIR))
      try requireProtection(folder, kind: .typeDirectory)
      try requireBackupEligibility(folder)
      try validateFiles(in: folder)
      let database = folder.appendingPathComponent("ledger.sqlite")
      let names = try manager.contentsOfDirectory(atPath: folder.path)
      if !names.contains("ledger.sqlite") {
        guard
          !names.contains(where: {
            ["ledger.sqlite-wal", "ledger.sqlite-shm", "ledger.sqlite-journal"].contains($0)
          })
        else {
          throw OpenError.unavailable
        }
        // The exclusively created file is empty until its protection has been checked.
        let descriptor = open(
          database.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
          mode_t(S_IRUSR | S_IWUSR))
        guard descriptor >= 0 else { throw OpenError.unavailable }
        guard close(descriptor) == 0 else { throw OpenError.unavailable }
        try manager.setAttributes([.protectionKey: protection], ofItemAtPath: database.path)
        try requireProtection(database, kind: .typeRegular)
        try requireBackupEligibility(database)
      }
      let store = try LedgerRepository(url: database)
      try validateFiles(in: folder)
      return store
    } catch {
      // Do not forward paths, SQL, values, or raw errors into UI or logs.
      throw OpenError.unavailable
    }
  }

  private static func validateFiles(in directory: URL) throws {
    let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
    for name in [
      "ledger.sqlite", "ledger.sqlite-wal", "ledger.sqlite-shm", "ledger.sqlite-journal",
    ] where names.contains(name) {
      let file = directory.appendingPathComponent(name)
      try requireProtection(file, kind: .typeRegular)
      try requireBackupEligibility(file)
    }
  }

  private static func requireBackupEligibility(_ url: URL) throws {
    guard try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == false
    else {
      throw OpenError.unavailable
    }
  }

  private static func requireProtection(_ url: URL, kind: FileAttributeType) throws {
    try requireKind(url, kind: kind == .typeDirectory ? mode_t(S_IFDIR) : mode_t(S_IFREG))
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    guard attributes[.type] as? FileAttributeType == kind,
      attributes[.protectionKey] as? String == protection.rawValue
    else {
      throw OpenError.unavailable
    }
  }

  private static func requireKind(_ url: URL, kind: mode_t) throws {
    guard url.isFileURL else { throw OpenError.unavailable }
    var info = stat()
    guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == kind else {
      throw OpenError.unavailable
    }
  }
}
