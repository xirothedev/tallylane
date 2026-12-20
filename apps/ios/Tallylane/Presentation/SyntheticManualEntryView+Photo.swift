#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension SyntheticManualEntryView {
    func readSelectedPhoto() async {
      guard let selection = photoSelection else { return }
      photoLoading = true
      photoPreview = nil
      photoNotice = nil
      let initialDraft = draft
      defer {
        if !Task.isCancelled {
          photoLoading = false
          photoSelection = nil
        }
      }
      do {
        guard let loaded = try await loadSelectedPhoto(selection) else { return }
        try await applyLoadedPhoto(loaded.data, image: loaded.image, initialDraft: initialDraft)
      } catch {
        if !Task.isCancelled {
          photoPreview = nil
          photoNotice = "chat.photo.failure"
        }
      }
    }

    func loadSelectedPhoto(
      _ selection: PhotosPickerItem
    ) async throws -> (data: Data, image: CGImage)? {
      guard let data = try await selection.loadTransferable(type: Data.self),
        let image = await Task.detached(
          priority: .userInitiated,
          operation: {
            AgentPhotoReview.image(from: data)
          }
        ).value
      else {
        if !Task.isCancelled { photoNotice = "chat.photo.failure" }
        return nil
      }
      try Task.checkCancellation()
      return (data, image)
    }

    func applyLoadedPhoto(
      _ data: Data, image: CGImage, initialDraft: SyntheticManualEntry.Draft
    ) async throws {
      photoPreview = image
      let details = try await AgentPhotoReview.readDetails(image)
      try Task.checkCancellation()
      guard details.review != .sensitive else {
        photoPreview = nil
        photoNotice = "chat.photo.sensitive"
        return
      }
      guard draft == initialDraft else {
        photoNotice = "entry.photo.review"
        return
      }
      try applyReviewedPhoto(data: data, details: details)
    }

    func applyReviewedPhoto(data: Data, details: AgentPhotoReview.Details) throws {
      let fingerprint = AgentPhotoReview.fingerprint(for: data)
      try store.refreshFromRepository()
      if photoAlreadyRecorded(fingerprint) { return }
      if photoAlreadyDrafted(fingerprint) { return }
      applyPhotoSuggestion(details, fingerprint: fingerprint)
    }

    func photoAlreadyRecorded(_ fingerprint: String) -> Bool {
      guard
        store.records.contains(where: {
          $0.draft.photoFingerprints?.contains(fingerprint) == true
        })
      else { return false }
      photoPreview = nil
      photoNotice = "shortcuts.photo.alreadyReviewed"
      return true
    }

    func photoAlreadyDrafted(_ fingerprint: String) -> Bool {
      guard
        let existing = store.drafts.first(where: {
          $0.id != currentDraftID && $0.draft.photoFingerprints?.contains(fingerprint) == true
        })
      else { return false }
      if draft == lastSavedDraft, currentDraftID == nil, editingRecord == nil {
        loadDraft(existing)
      }
      photoPreview = nil
      photoNotice = "entry.photo.existingDraft"
      return true
    }

    func applyPhotoSuggestion(_ details: AgentPhotoReview.Details, fingerprint: String) {
      var reviewedDraft = draft
      let includeDate = currentDraftID == nil && draft.date == unmodifiedPhotoDate
      reviewedDraft.suggestPhotoFields(
        details, source: locale.appString("entry.photo.source"), includeDate: includeDate)
      if includeDate { unmodifiedPhotoDate = reviewedDraft.date }
      reviewedDraft.retainPhotoFingerprints([fingerprint])
      switch details.review {
      case .suggestion:
        photoNotice = "entry.photo.review"
      case .needsReview:
        photoNotice = "chat.photo.noAmount"
      case .sensitive:
        break
      }
      loadedDraftSnapshot = reviewedDraft
      draft = reviewedDraft
    }
  }

#endif
