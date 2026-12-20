#if os(iOS) && DEBUG
  import Darwin
  import Foundation

  /// A single-run synthetic registry inside a caller-owned app directory.
  ///
  /// It never replaces or removes an existing root and is not race-safe.
  nonisolated enum ProbeRegistry {
    enum RegistryError: Error { case unavailable }
    private static let rootName = "TallylaneDeviceProbeRuns"
    private static let protection = FileProtectionType.completeUntilFirstUserAuthentication

    static func create(in base: URL) throws -> ProbeProtectedStore {
      do {
        try requireKind(base, mode_t(S_IFDIR))
        let root = base.appendingPathComponent(rootName, isDirectory: true)
        try createDirectory(root)
        let runs = root.appendingPathComponent("runs", isDirectory: true)
        try createDirectory(runs)
        let id = UUID()
        let store = try ProbeProtectedStore.create(in: runs, id: id)
        let marker = root.appendingPathComponent("run-id")
        try Data(id.uuidString.utf8).write(
          to: marker,
          options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
        try requireProtection(marker, mode_t(S_IFREG))
        guard try readID(in: root) == id else { throw RegistryError.unavailable }
        return store
      } catch { throw RegistryError.unavailable }
    }

    static func open(in base: URL) throws -> ProbeProtectedStore {
      do {
        try requireKind(base, mode_t(S_IFDIR))
        let root = base.appendingPathComponent(rootName, isDirectory: true)
        let id = try readID(in: root)
        let runs = root.appendingPathComponent("runs", isDirectory: true)
        guard try ProbeRunLocation.discover(in: runs) == id else { throw RegistryError.unavailable }
        return try ProbeProtectedStore.open(in: runs, id: id)
      } catch { throw RegistryError.unavailable }
    }

    private static func readID(in root: URL) throws -> UUID {
      try requireDirectory(root)
      let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
      guard Set(names) == Set(["runs", "run-id"]) else { throw RegistryError.unavailable }
      let runs = root.appendingPathComponent("runs", isDirectory: true)
      try requireDirectory(runs)
      let marker = root.appendingPathComponent("run-id")
      try requireProtection(marker, mode_t(S_IFREG))
      let data = try Data(contentsOf: marker)
      guard data.count == 36, let text = String(data: data, encoding: .utf8),
        let id = UUID(uuidString: text), id.uuidString == text
      else { throw RegistryError.unavailable }
      return id
    }

    private static func createDirectory(_ url: URL) throws {
      guard mkdir(url.path, mode_t(S_IRWXU)) == 0 else { throw RegistryError.unavailable }
      try FileManager.default.setAttributes([.protectionKey: protection], ofItemAtPath: url.path)
      var target = url
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try target.setResourceValues(values)
      try requireDirectory(url)
    }

    private static func requireDirectory(_ url: URL) throws {
      try requireProtection(url, mode_t(S_IFDIR))
      guard try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
      else { throw RegistryError.unavailable }
    }

    private static func requireProtection(_ url: URL, _ kind: mode_t) throws {
      try requireKind(url, kind)
      let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
      guard attributes[.protectionKey] as? String == protection.rawValue else {
        throw RegistryError.unavailable
      }
    }

    private static func requireKind(_ url: URL, _ kind: mode_t) throws {
      guard url.isFileURL else { throw RegistryError.unavailable }
      var info = stat()
      guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == kind else {
        throw RegistryError.unavailable
      }
    }
  }
#endif
