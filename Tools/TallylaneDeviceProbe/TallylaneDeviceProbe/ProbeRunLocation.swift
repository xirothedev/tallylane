#if os(iOS) && DEBUG
  import Darwin
  import Foundation

  /// Creates only a new, empty synthetic file.
  ///
  /// It never opens a database, schedules work, removes prior runs, or adopts an existing
  /// directory.
  nonisolated enum ProbeRunLocation {
    enum LocationError: Error { case unavailable }
    private static let protection = FileProtectionType.completeUntilFirstUserAuthentication

    static func create(in root: URL, id: UUID = UUID()) throws -> URL {
      do {
        try requireKind(root, mode_t(S_IFDIR))
        let directory = root.appendingPathComponent("probe-\(id.uuidString)", isDirectory: true)
        guard mkdir(directory.path, mode_t(S_IRWXU)) == 0 else { throw LocationError.unavailable }
        try FileManager.default.setAttributes(
          [.protectionKey: protection], ofItemAtPath: directory.path)
        try requireProtection(directory, mode_t(S_IFDIR))
        var excludedDirectory = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try excludedDirectory.setResourceValues(values)
        guard
          try excludedDirectory.resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup == true
        else { throw LocationError.unavailable }

        let file = directory.appendingPathComponent("synthetic.sqlite")
        let descriptor = open(
          file.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC,
          mode_t(S_IRUSR | S_IWUSR))
        guard descriptor >= 0 else { throw LocationError.unavailable }
        guard close(descriptor) == 0 else { throw LocationError.unavailable }
        try FileManager.default.setAttributes([.protectionKey: protection], ofItemAtPath: file.path)
        try requireProtection(file, mode_t(S_IFREG))
        return try validate(in: root, id: id)
      } catch {
        // Do not expose paths, attributes, or underlying errors in the UI.
        throw LocationError.unavailable
      }
    }

    /// Recheck only a specifically identified synthetic run.
    ///
    /// This does not open SQLite, change attributes, or verify future sidecar creation.
    static func validate(in root: URL, id: UUID) throws -> URL {
      do {
        try requireKind(root, mode_t(S_IFDIR))
        let directory = root.appendingPathComponent("probe-\(id.uuidString)", isDirectory: true)
        try requireProtection(directory, mode_t(S_IFDIR))
        guard
          try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup == true
        else { throw LocationError.unavailable }
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        let allowed = Set([
          "synthetic.sqlite", "synthetic.sqlite-wal", "synthetic.sqlite-shm",
          "synthetic.sqlite-journal",
        ])
        guard names.contains("synthetic.sqlite"), Set(names).isSubset(of: allowed) else {
          throw LocationError.unavailable
        }
        for name in names {
          try requireProtection(directory.appendingPathComponent(name), mode_t(S_IFREG))
        }
        return directory.appendingPathComponent("synthetic.sqlite")
      } catch {
        throw LocationError.unavailable
      }
    }

    /// Identifies a single candidate without opening or modifying SQLite.
    ///
    /// More than one entry, unknown names, or invalid metadata fails closed.
    static func discover(in root: URL) throws -> UUID? {
      do {
        try requireKind(root, mode_t(S_IFDIR))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        guard let id = try ProbeRunInventory.soleRun(in: names) else { return nil }
        _ = try validate(in: root, id: id)
        return id
      } catch {
        throw LocationError.unavailable
      }
    }

    private static func requireKind(_ url: URL, _ kind: mode_t) throws {
      guard url.isFileURL else { throw LocationError.unavailable }
      var info = stat()
      guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == kind else {
        throw LocationError.unavailable
      }
    }

    private static func requireProtection(_ url: URL, _ kind: mode_t) throws {
      try requireKind(url, kind)
      let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
      guard attributes[.protectionKey] as? String == protection.rawValue else {
        throw LocationError.unavailable
      }
    }
  }
#endif
