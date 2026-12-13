import Foundation

/// One notification forwarded by a Shortcuts automation, as stored before review.
nonisolated struct PendingCapture: Codable, Equatable, Identifiable, Sendable {
  let id: UUID
  let receivedAt: Date
  let channel: String
  let bank: String
  let bundleIdentifier: String?
  let appName: String?
  let title: String
  let subtitle: String?
  let body: String
  let sender: String?
  let recipients: String?
}

/// Local store for notification captures forwarded by a Shortcuts automation, before
/// the user reviews them. Raw text stays on this device: it is never synced, and only
/// redacted fixtures enter the repository.
///
/// Location, Class C protection, backup exclusion, strict decoding, and deletion follow
/// ADR 0005 and the pre-conditions of ADR 0003.
actor PendingCaptureStore {
  enum StoreError: Error, Equatable { case unavailable, damaged }

  static let shared = PendingCaptureStore()

  private let directoryName = "PendingCaptures"
  private let fileName = "captures.jsonl"
  private let protection = FileProtectionType.completeUntilFirstUserAuthentication

  /// The app's Application Support directory, the only production base.
  static func defaultBase() throws -> URL {
    try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
  }

  func append(_ capture: PendingCapture, in base: URL) throws {
    try coordinate(in: base, writing: true) { directory in
      let file = log(in: directory)
      var records = try readLog(at: file)
      guard !records.contains(where: { $0.id == capture.id }) else { return }
      records.append(capture)
      try prepare(directory)
      try writeLog(records, to: file)
    }
  }

  func readAll(in base: URL) throws -> [PendingCapture] {
    try coordinate(in: base, writing: false) { try readLog(at: log(in: $0)) }
  }

  @discardableResult
  func remove(id: UUID, in base: URL) throws -> [PendingCapture] {
    try coordinate(in: base, writing: true) { directory in
      let file = log(in: directory)
      var records = try readLog(at: file)
      guard let index = records.firstIndex(where: { $0.id == id }) else { return records }
      records.remove(at: index)
      if records.isEmpty {
        try removeLog(at: file)
      } else {
        try prepare(directory)
        try writeLog(records, to: file)
      }
      return records
    }
  }

  func deleteAll(in base: URL) throws {
    try coordinate(in: base, writing: true) { try removeLog(at: log(in: $0)) }
  }

  // Intent and app operations may use different processes. Coordinate on their shared
  // directory, whose identity stays stable when the log is replaced or removed.
  private func coordinate<T>(
    in base: URL, writing: Bool, _ operation: (URL) throws -> T
  ) throws -> T {
    do {
      let directory = base.appendingPathComponent(directoryName, isDirectory: true)
      let coordinator = NSFileCoordinator(filePresenter: nil)
      var result: Result<T, Error>?
      var error: NSError?
      if writing {
        coordinator.coordinate(writingItemAt: directory, options: [], error: &error) { url in
          result = Result { try operation(url) }
        }
      } else {
        coordinator.coordinate(readingItemAt: directory, options: [], error: &error) { url in
          result = Result { try operation(url) }
        }
      }
      guard error == nil, let result else { throw StoreError.unavailable }
      return try result.get()
    } catch let error as StoreError {
      throw error
    } catch {
      throw StoreError.unavailable
    }
  }

  private func log(in directory: URL) -> URL {
    directory.appendingPathComponent(fileName, isDirectory: false)
  }

  private func prepare(_ directory: URL) throws {
    if !FileManager.default.fileExists(atPath: directory.path) {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: false,
        attributes: [.protectionKey: protection])
    }
    try excludeFromBackup(directory)
  }

  private func readLog(at file: URL) throws -> [PendingCapture] {
    let data: Data
    do {
      data = try Data(contentsOf: file)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return []
    }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    do {
      return try data.split(separator: 0x0A).map {
        try decoder.decode(PendingCapture.self, from: $0)
      }
    } catch {
      throw StoreError.damaged
    }
  }

  private func writeLog(_ records: [PendingCapture], to file: URL) throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    var data = Data()
    for record in records {
      data.append(try encoder.encode(record))
      data.append(0x0A)
    }
    try data.write(
      to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    try excludeFromBackup(file)
  }

  private func removeLog(at file: URL) throws {
    do {
      try FileManager.default.removeItem(at: file)
    } catch let error as CocoaError where error.code == .fileNoSuchFile {
      return
    }
  }

  private func excludeFromBackup(_ url: URL) throws {
    var target = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try target.setResourceValues(values)
  }

}
