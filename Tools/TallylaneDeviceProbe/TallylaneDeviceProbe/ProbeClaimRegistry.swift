#if os(iOS) && DEBUG
  import Darwin
  import Foundation
  import GRDB

  /// An independent, exclusively created synthetic claim registry.
  ///
  /// It is not called by the app or scheduler. Partial creation is retained, never reset.
  nonisolated enum ProbeClaimRegistry {
    enum RegistryError: Error { case unavailable }
    private static let rootName = "TallylaneDeviceProbeClaim-v1"
    private static let protection = FileProtectionType.completeUntilFirstUserAuthentication
    private static let runID = UUID(uuidString: "C599BD86-B9C1-44A0-A4B8-C21A1CE1A5D2")

    static func create(in base: URL) throws -> ProbeProtectedClaim {
      do {
        guard let runID else { throw RegistryError.unavailable }
        try requireDirectory(base)
        let root = base.appendingPathComponent(rootName, isDirectory: true)
        guard mkdir(root.path, mode_t(S_IRWXU)) == 0 else { throw RegistryError.unavailable }
        try FileManager.default.setAttributes([.protectionKey: protection], ofItemAtPath: root.path)
        var excluded = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try excluded.setResourceValues(values)
        try requireRoot(root)
        let path = try ProbeRunLocation.create(in: root, id: runID)
        let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(path: path.path), create: true)
        try validate(root: root, id: runID)
        return ProbeProtectedClaim(root: root, id: runID, ledger: ledger)
      } catch { throw RegistryError.unavailable }
    }

    static func open(in base: URL) throws -> ProbeProtectedClaim {
      do {
        guard let runID else { throw RegistryError.unavailable }
        try requireDirectory(base)
        let root = base.appendingPathComponent(rootName, isDirectory: true)
        try validate(root: root, id: runID)
        let path = try ProbeRunLocation.validate(in: root, id: runID)
        do {
          var configuration = Configuration()
          configuration.readonly = true
          let queue = try DatabaseQueue(path: path.path, configuration: configuration)
          _ = try ProbeSubmissionLedger(queue: queue, create: false)
        }
        try validate(root: root, id: runID)
        let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(path: path.path), create: false)
        try validate(root: root, id: runID)
        return ProbeProtectedClaim(root: root, id: runID, ledger: ledger)
      } catch { throw RegistryError.unavailable }
    }

    fileprivate static func validate(root: URL, id: UUID) throws {
      try requireRoot(root)
      guard try ProbeRunLocation.discover(in: root) == id else { throw RegistryError.unavailable }
    }

    private static func requireRoot(_ root: URL) throws {
      try requireDirectory(root)
      let attributes = try FileManager.default.attributesOfItem(atPath: root.path)
      guard attributes[.protectionKey] as? String == protection.rawValue,
        try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
      else { throw RegistryError.unavailable }
    }

    private static func requireDirectory(_ url: URL) throws {
      guard url.isFileURL else { throw RegistryError.unavailable }
      var info = stat()
      guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else {
        throw RegistryError.unavailable
      }
    }
  }

  /// Validation after a committed claim can fail, so any error is uncertain.
  nonisolated final class ProbeProtectedClaim: @unchecked Sendable {
    private let ledger: ProbeSubmissionLedger
    private let validate: @Sendable () throws -> Void

    fileprivate init(root: URL, id: UUID, ledger: ProbeSubmissionLedger) {
      self.ledger = ledger
      self.validate = { try ProbeClaimRegistry.validate(root: root, id: id) }
    }

    /// Test-only seam; never use with the actual diagnostic registry.
    init(testing ledger: ProbeSubmissionLedger, validate: @escaping @Sendable () throws -> Void) {
      self.ledger = ledger
      self.validate = validate
    }

    func claim(_ claimID: UUID) throws -> Bool {
      do {
        try validate()
        let claimed = try ledger.claim(claimID)
        try validate()
        return claimed
      } catch { throw ProbeClaimRegistry.RegistryError.unavailable }
    }

    func claimedID() throws -> UUID? {
      do {
        try validate()
        let claimID = try ledger.claimedID()
        try validate()
        return claimID
      } catch { throw ProbeClaimRegistry.RegistryError.unavailable }
    }
  }
#endif
