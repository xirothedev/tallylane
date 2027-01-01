import Foundation
import TallylanePrototype

/// Temporary copies of server attachments for Quick Look; removed at the next launch.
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
