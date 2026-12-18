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
  case unreadable
}

/// Keeps one user-imported GGUF file and its digest. It does not run the model.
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

  func current() -> ImportedModel? {
    guard let data = try? Data(contentsOf: metadataURL) else { return nil }
    return try? JSONDecoder().decode(ImportedModel.self, from: data)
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
    let staged = directory.appending(path: "import-\(UUID().uuidString)")
    try manager.copyItem(at: url, to: staged)
    defer { try? manager.removeItem(at: staged) }
    let sha256 = try Self.sha256(of: staged)
    let fileName = "\(sha256).gguf"
    let destination = directory.appending(path: fileName)
    if !manager.fileExists(atPath: destination.path) {
      try manager.moveItem(at: staged, to: destination)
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
    if let model = current() {
      try? FileManager.default.removeItem(at: directory.appending(path: model.fileName))
    }
    try? FileManager.default.removeItem(at: metadataURL)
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
}
