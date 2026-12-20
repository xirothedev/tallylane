import AppIntents
import Foundation
import UniformTypeIdentifiers

#if DEBUG
  enum ShortcutPhotoPilot {
    static let preferenceKey = "syntheticPhotoShortcutEnabled"
    static let durableLedgerArgument = "-prototype-durable-ledger"

    static var isEnabled: Bool {
      ProcessInfo.processInfo.arguments.contains(durableLedgerArgument)
        || UserDefaults.standard.bool(forKey: preferenceKey)
    }
  }

  /// Shortcuts receives an image the user explicitly shared.
  ///
  /// Only the local OCR proposal is stored, as a draft in the synthetic editor's ledger.
  struct IngestPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "dock.transaction.photo"
    static let openAppWhenRun = true
    static let didSave = Notification.Name("tallylane.shortcutPhotoDraftAvailable")

    @Parameter(title: "chat.photo.add", supportedContentTypes: [.image])
    var image: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
      guard ShortcutPhotoPilot.isEnabled else {
        return .result(dialog: "shortcuts.photo.unavailable")
      }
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

      let fingerprint = AgentPhotoReview.fingerprint(for: data)
      let language =
        AppLanguage.preferences.string(forKey: AppLanguage.preferenceKey)
        .flatMap(AppLanguage.init(rawValue:)) ?? .system
      let source = language.locale(following: .current).appString("entry.photo.source")
      do {
        let store = SyntheticManualEntry.MemoryStore.forPrototype()
        guard
          try store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: source) != nil
        else {
          return .result(dialog: "shortcuts.photo.alreadyReviewed")
        }
        NotificationCenter.default.post(name: Self.didSave, object: nil)
        return .result(dialog: "shortcuts.photo.saved")
      } catch {
        return .result(dialog: "shortcuts.photo.unavailable")
      }
    }
  }
#endif
