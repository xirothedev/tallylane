import Foundation
import GRDB
import TallylanePrototype

struct PersonalWorkDatabase: PersonalWorkPersistence {
  private let database: DatabaseQueue

  init(in directory: URL) throws {
    let manager = FileManager.default
    let protection = FileProtectionType.completeUntilFirstUserAuthentication
    try manager.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: protection])
    let url = directory.appendingPathComponent("workspace.sqlite")
    if !manager.fileExists(atPath: url.path) {
      // Establish protection before the first user record is written.
      do {
        try Data().write(
          to: url,
          options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
      } catch CocoaError.fileWriteFileExists {
        // Another scene initialized the shared database.
      }
    }

    var configuration = Configuration()
    configuration.prepareDatabase { connection in
      try connection.execute(sql: "PRAGMA secure_delete = ON")
      try connection.execute(sql: "PRAGMA temp_store = MEMORY")
    }
    database = try DatabaseQueue(path: url.path, configuration: configuration)
    var migrator = DatabaseMigrator()
    migrator.registerMigration("personalWork.v1") { connection in
      try connection.execute(
        sql: """
          CREATE TABLE workspace (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            revision TEXT NOT NULL,
            snapshot BLOB NOT NULL
          );
          CREATE TABLE document_file (
            id TEXT PRIMARY KEY NOT NULL,
            contents BLOB NOT NULL
          );
          """)
    }
    migrator.registerMigration("personalWork.v2.artifacts") { _ in
      // Snapshot blobs stay in place. Artifact fields decode with Document defaults.
    }
    try migrator.migrate(database)
  }

  static func forApp(testID: UUID? = nil) throws -> Self {
    let root = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    let name =
      testID.map { "TallylanePersonalWorkTest-\($0.uuidString)" } ?? "TallylanePersonalWork"
    return try Self(in: root.appendingPathComponent(name, isDirectory: true))
  }

  func load() throws -> PersonalWorkSnapshot {
    try database.read { connection in
      guard
        let bytes = try Data.fetchOne(
          connection, sql: "SELECT snapshot FROM workspace WHERE id = 1")
      else { return .init() }
      return try PropertyListDecoder().decode(PersonalWorkSnapshot.self, from: bytes)
    }
  }

  func commit(
    _ snapshot: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>
  ) throws {
    guard let revision = snapshot.revision else { throw PersonalWorkError.invalid }
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let bytes = try encoder.encode(snapshot)
    try database.write { connection in
      let current = try String.fetchOne(
        connection, sql: "SELECT revision FROM workspace WHERE id = 1")
      guard current == previous.revision?.uuidString else { throw PersonalWorkError.stale }
      for attachment in attachments {
        try connection.execute(
          sql: "INSERT INTO document_file (id, contents) VALUES (?, ?)",
          arguments: [attachment.metadata.id.uuidString, attachment.bytes])
      }
      for id in attachmentIDs {
        try connection.execute(
          sql: "DELETE FROM document_file WHERE id = ?", arguments: [id.uuidString])
      }
      try connection.execute(
        sql: """
          INSERT INTO workspace (id, revision, snapshot) VALUES (1, ?, ?)
          ON CONFLICT(id) DO UPDATE SET revision = excluded.revision, snapshot = excluded.snapshot
          """, arguments: [revision.uuidString, bytes])
    }
  }

  func data(for attachmentID: UUID) throws -> Data {
    try database.read { connection in
      guard
        let bytes = try Data.fetchOne(
          connection, sql: "SELECT contents FROM document_file WHERE id = ?",
          arguments: [attachmentID.uuidString])
      else { throw PersonalWorkError.unavailable }
      return bytes
    }
  }
}

struct UnavailablePersonalWorkDatabase: PersonalWorkPersistence {
  func load() throws -> PersonalWorkSnapshot { throw PersonalWorkError.unavailable }
  func commit(
    _ snapshot: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>
  ) throws {
    throw PersonalWorkError.unavailable
  }
  func data(for attachmentID: UUID) throws -> Data { throw PersonalWorkError.unavailable }
}

enum DocumentPreviewCache {
  nonisolated private static let prefix = "DocumentPreview-"

  static func clearAbandonedPreviews() {
    let manager = FileManager.default
    let root = manager.temporaryDirectory
    guard let items = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
    else { return }
    for item in items where item.lastPathComponent.hasPrefix(prefix) {
      let suffix = item.lastPathComponent.dropFirst(prefix.count)
      if UUID(uuidString: String(suffix)) != nil { try? manager.removeItem(at: item) }
    }
  }

  nonisolated static func stage(_ bytes: Data, as name: String) throws -> (
    directory: URL, file: URL
  ) {
    let manager = FileManager.default
    let basename = (name as NSString).lastPathComponent
    guard !basename.isEmpty, basename != ".", basename != ".." else {
      throw PersonalWorkError.invalid
    }
    let directory = manager.temporaryDirectory
      .appendingPathComponent("\(prefix)\(UUID().uuidString)", isDirectory: true)
    let file = directory.appendingPathComponent(basename)
    do {
      try manager.createDirectory(
        at: directory, withIntermediateDirectories: false,
        attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
      try bytes.write(
        to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    } catch {
      try? manager.removeItem(at: directory)
      throw error
    }
    return (directory, file)
  }
}
