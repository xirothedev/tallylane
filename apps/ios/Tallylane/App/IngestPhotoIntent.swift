import AppIntents
import CryptoKit
import Foundation
import UniformTypeIdentifiers

#if DEBUG
  /// Shortcuts receives an image the user explicitly shared. Only the local OCR
  /// proposal is stored, as a draft in the synthetic editor's ledger.
  struct IngestPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "dock.transaction.photo"
    static let openAppWhenRun = true
    static let draftAvailable = Notification.Name("tallylane.shortcutPhotoDraftAvailable")

    @Parameter(title: "chat.photo.add", supportedContentTypes: [.image])
    var image: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      if let type = image.type, !type.conforms(to: .image) {
        return .result(dialog: "chat.photo.failure")
      }
      let data: Data
      if let url = image.fileURL {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        // Read no more than one byte past the limit, even if the file grows
        // after Shortcuts hands it over.
        guard let file = try? FileHandle(forReadingFrom: url) else {
          return .result(dialog: "chat.photo.failure")
        }
        defer { try? file.close() }
        guard let bytes = try? file.read(upToCount: AgentPhotoReview.maximumImageBytes + 1) else {
          return .result(dialog: "chat.photo.failure")
        }
        data = bytes
      } else {
        data = image.data
      }
      guard let decoded = AgentPhotoReview.image(from: data),
        let photo = try? await AgentPhotoReview.readDetails(decoded)
      else { return .result(dialog: "chat.photo.failure") }
      try Task.checkCancellation()
      guard photo.review != .sensitive else { return .result(dialog: "chat.photo.sensitive") }

      let digest = Array(SHA256.hash(data: data).prefix(16))
      let id = UUID(
        uuid: (
          digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
          digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14],
          digest[15]
        ))
      let language =
        AppLanguage.preferences.string(forKey: AppLanguage.preferenceKey)
        .flatMap(AppLanguage.init(rawValue:)) ?? .system
      let source = language.locale(following: .current).appString("entry.photo.source")
      do {
        let store = SyntheticManualEntry.MemoryStore.forPrototype()
        guard try store.saveShortcutPhotoDraft(photo, id: id, source: source) != nil else {
          return .result(dialog: "shortcuts.photo.alreadyReviewed")
        }
        NotificationCenter.default.post(name: Self.draftAvailable, object: id)
        return .result(dialog: "shortcuts.photo.saved")
      } catch {
        return .result(dialog: "shortcuts.photo.unavailable")
      }
    }
  }
#endif
