import Foundation
import GRDB
import TallylanePrototype

/// The workspace database that earlier builds kept on the device.
///
/// It is read once, copied to the signed-in account and then removed; nothing writes to it.
nonisolated struct LegacyPersonalWork: Sendable {
  let directory: URL
  private var file: URL { directory.appendingPathComponent("workspace.sqlite") }

  static var forApp: Self {
    Self(
      directory: URL.applicationSupportDirectory.appendingPathComponent(
        "TallylanePersonalWork", isDirectory: true))
  }

  /// The stored work and the bytes of its attachments, or nil when there is nothing to move.
  func read() throws -> (PersonalWorkSnapshot, [UUID: Data])? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    let database = try DatabaseQueue(path: file.path)
    return try database.read { connection in
      guard
        let bytes = try Data.fetchOne(
          connection, sql: "SELECT snapshot FROM workspace WHERE id = 1")
      else { return nil }
      let snapshot = try PropertyListDecoder().decode(PersonalWorkSnapshot.self, from: bytes)
      var files: [UUID: Data] = [:]
      for attachment in snapshot.documents.flatMap(\.attachments) {
        files[attachment.id] = try Data.fetchOne(
          connection, sql: "SELECT contents FROM document_file WHERE id = ?",
          arguments: [attachment.id.uuidString])
      }
      return (snapshot, files)
    }
  }

  /// Removes everything an earlier build left, including what was set aside.
  func discard() {
    try? FileManager.default.removeItem(at: directory)
  }

  /// Deletes the database, or sets it aside when part of it could not be moved.
  func finish(keeping: Bool) throws {
    if keeping {
      try FileManager.default.moveItem(
        at: file, to: directory.appendingPathComponent("workspace.not-uploaded.sqlite"))
    } else {
      try FileManager.default.removeItem(at: directory)
    }
  }
}
