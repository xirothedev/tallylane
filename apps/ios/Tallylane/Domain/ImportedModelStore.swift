import CryptoKit
import Foundation

nonisolated struct ImportedModel: Codable, Equatable, Sendable {
  let name: String
  let fileName: String
  let byteCount: Int
  let sha256: String
}

nonisolated enum ImportedModelError: Error, Equatable {
  case invalidSize
  case notGGUF
  case unreadable
}

/// Keeps one user-imported GGUF file and its digest.
///
/// It does not run the model.
nonisolated struct ImportedModelStore: Sendable {
  static let maximumByteCount = 2_000_000_000
  private let directory: URL
  private let metadataURL: URL

  init(directory: URL? = nil) {
    let base =
      directory
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appending(path: "AutomationModels", directoryHint: .isDirectory)
    self.directory = base
    self.metadataURL = base.appending(path: "imported.json")
  }

  /// The recorded model, only while its file still matches the recorded size.
  func current() -> ImportedModel? {
    guard let data = try? Data(contentsOf: metadataURL),
      let model = try? JSONDecoder().decode(ImportedModel.self, from: data),
      let size = try? directory.appending(path: model.fileName)
        .resourceValues(forKeys: [.fileSizeKey]).fileSize,
      size == model.byteCount
    else { return nil }
    return model
  }

  func importModel(from url: URL) throws -> ImportedModel {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let byteCount = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard byteCount > 0, byteCount <= Self.maximumByteCount else {
      throw ImportedModelError.invalidSize
    }
    let manager = FileManager.default
    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    Self.excludeFromBackup(directory)
    let staged = directory.appending(path: "import-\(UUID().uuidString)")
    try manager.copyItem(at: url, to: staged)
    defer { try? manager.removeItem(at: staged) }
    guard try Self.hasGGUFMagic(staged) else { throw ImportedModelError.notGGUF }
    let sha256 = try Self.sha256(of: staged)
    let fileName = "\(sha256).gguf"
    let destination = directory.appending(path: fileName)
    if !manager.fileExists(atPath: destination.path) {
      try manager.moveItem(at: staged, to: destination)
      Self.excludeFromBackup(destination)
    }
    let model = ImportedModel(
      name: url.deletingPathExtension().lastPathComponent,
      fileName: fileName,
      byteCount: byteCount,
      sha256: sha256
    )
    try JSONEncoder().encode(model).write(to: metadataURL, options: .atomic)
    return model
  }

  func remove() throws {
    let manager = FileManager.default
    if let data = try? Data(contentsOf: metadataURL),
      let model = try? JSONDecoder().decode(ImportedModel.self, from: data)
    {
      let file = directory.appending(path: model.fileName)
      if manager.fileExists(atPath: file.path) { try manager.removeItem(at: file) }
    }
    if manager.fileExists(atPath: metadataURL.path) {
      try manager.removeItem(at: metadataURL)
    }
  }

  static func sha256(of url: URL) throws -> String {
    guard let handle = try? FileHandle(forReadingFrom: url) else {
      throw ImportedModelError.unreadable
    }
    defer { try? handle.close() }
    var hasher = SHA256()
    while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
      hasher.update(data: chunk)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }

  private static func hasGGUFMagic(_ url: URL) throws -> Bool {
    guard let handle = try? FileHandle(forReadingFrom: url) else {
      throw ImportedModelError.unreadable
    }
    defer { try? handle.close() }
    return try handle.read(upToCount: 4) == Data("GGUF".utf8)
  }

  private static func excludeFromBackup(_ url: URL) {
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var target = url
    try? target.setResourceValues(values)
  }
}
