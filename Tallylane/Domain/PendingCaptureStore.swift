import Foundation

/// One notification forwarded by a Shortcuts automation, as stored before review.
nonisolated struct PendingCapture: Codable, Equatable, Sendable {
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
  enum StoreError: Error, Equatable { case unavailable }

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
    do {
      let data = try encode(capture)
      let directory = try prepare(in: base)
      let file = directory.appendingPathComponent(fileName, isDirectory: false)
      let existing = (try? Data(contentsOf: file)) ?? Data()
      var updated = existing
      updated.append(data)
      updated.append(0x0A)
      try updated.write(
        to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      try excludeFromBackup(file)
    } catch {
      throw StoreError.unavailable
    }
  }

  func readAll(in base: URL) throws -> [PendingCapture] {
    do {
      let file = base.appendingPathComponent(directoryName, isDirectory: true)
        .appendingPathComponent(fileName, isDirectory: false)
      guard FileManager.default.fileExists(atPath: file.path) else { return [] }
      let data = try Data(contentsOf: file)
      return try data.split(separator: 0x0A).map { line in
        try decode(Data(line))
      }
    } catch {
      throw StoreError.unavailable
    }
  }

  func deleteAll(in base: URL) throws {
    do {
      let directory = base.appendingPathComponent(directoryName, isDirectory: true)
      guard FileManager.default.fileExists(atPath: directory.path) else { return }
      try FileManager.default.removeItem(at: directory)
    } catch {
      throw StoreError.unavailable
    }
  }

  private func prepare(in base: URL) throws -> URL {
    let directory = base.appendingPathComponent(directoryName, isDirectory: true)
    if !FileManager.default.fileExists(atPath: directory.path) {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: false,
        attributes: [.protectionKey: protection])
      try excludeFromBackup(directory)
    }
    return directory
  }

  private func excludeFromBackup(_ url: URL) throws {
    var target = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try target.setResourceValues(values)
  }

  private func encode(_ capture: PendingCapture) throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(capture)
  }

  private func decode(_ data: Data) throws -> PendingCapture {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(PendingCapture.self, from: data)
  }
}
