#if DEBUG
  import Foundation

  /// One notification or message forwarded by an older build's user-configured Shortcuts
  /// automation.
  ///
  /// Capture is disabled now; this type remains only to read and delete what an earlier build
  /// stored.
  nonisolated struct ProbeNotificationCapture: Codable, Sendable, Equatable {
    let id: UUID
    let recordedAt: Date
    let receivedAt: Date
    let channel: String
    let bundleIdentifier: String?
    let appName: String?
    let title: String
    let subtitle: String?
    let body: String
    let sender: String?
    let recipients: String?
  }

  /// Serialized JSONL storage for forwarded notifications.
  ///
  /// No app-intent or UI surface appends any more. Append is exercised only by synthetic tests and
  /// fails closed without writing when the existing log cannot be read. The directory uses Class C
  /// protection on iOS and is excluded from backup. Appending is serialized in one process; it is
  /// not a cross-process guarantee. Timestamps keep whole-second precision.
  actor ProbeNotificationLog {
    enum LogError: Error { case unavailable }

    static let shared = ProbeNotificationLog()

    private let directoryName = "TallylaneNotificationCapture"
    private let fileName = "captures.jsonl"
    private let readFile: @Sendable (URL) throws -> Data
    #if os(iOS)
      private let protection = FileProtectionType.completeUntilFirstUserAuthentication
    #endif

    /// The read seam lets tests deterministically exercise a failed read.
    ///
    /// It cannot enable capture or change what is written.
    init(readFile: @escaping @Sendable (URL) throws -> Data = { try Data(contentsOf: $0) }) {
      self.readFile = readFile
    }

    func append(_ capture: ProbeNotificationCapture, in base: URL) throws {
      do {
        let data = try encode(capture)
        let directory = try prepare(in: base)
        let file = directory.appendingPathComponent(fileName, isDirectory: false)
        // A read or protection failure must never be treated as an empty log:
        // rewriting then would silently discard earlier captures.
        let existing: Data
        if FileManager.default.fileExists(atPath: file.path) {
          existing = try readFile(file)
        } else {
          existing = Data()
        }
        var updated = existing
        updated.append(data)
        updated.append(0x0A)
        #if os(iOS)
          try updated.write(
            to: file,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
          try updated.write(to: file, options: [.atomic])
        #endif
        try excludeFromBackup(file)
      } catch {
        throw LogError.unavailable
      }
    }

    func readAll(in base: URL) throws -> [ProbeNotificationCapture] {
      let file = base.appendingPathComponent(directoryName, isDirectory: true)
        .appendingPathComponent(fileName, isDirectory: false)
      guard FileManager.default.fileExists(atPath: file.path) else { return [] }
      let data = try Data(contentsOf: file)
      return try data.split(separator: 0x0A).map { line in
        try decode(Data(line))
      }
    }

    func deleteAll(in base: URL) throws {
      let directory = base.appendingPathComponent(directoryName, isDirectory: true)
      guard FileManager.default.fileExists(atPath: directory.path) else { return }
      try FileManager.default.removeItem(at: directory)
    }

    private func prepare(in base: URL) throws -> URL {
      do {
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
          #if os(iOS)
            try FileManager.default.createDirectory(
              at: directory, withIntermediateDirectories: false,
              attributes: [.protectionKey: protection])
          #else
            try FileManager.default.createDirectory(
              at: directory, withIntermediateDirectories: false)
          #endif
          try excludeFromBackup(directory)
        }
        return directory
      } catch {
        throw LogError.unavailable
      }
    }

    private func excludeFromBackup(_ url: URL) throws {
      var target = url
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try target.setResourceValues(values)
    }

    private func encode(_ capture: ProbeNotificationCapture) throws -> Data {
      let encoder = JSONEncoder()
      encoder.dateEncodingStrategy = .iso8601
      encoder.outputFormatting = [.sortedKeys]
      return try encoder.encode(capture)
    }

    private func decode(_ data: Data) throws -> ProbeNotificationCapture {
      let decoder = JSONDecoder()
      decoder.dateDecodingStrategy = .iso8601
      return try decoder.decode(ProbeNotificationCapture.self, from: data)
    }
  }
#endif
