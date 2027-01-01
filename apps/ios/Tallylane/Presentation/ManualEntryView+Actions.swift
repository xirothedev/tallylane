import Accessibility
import PhotosUI
import SwiftUI

extension ManualEntryView {
  var hasUnsavedEntry: Bool {
    !draftsOnly && !saved && !savedDraft && draft != lastSavedDraft
  }

  func requestClose() {
    guard !photoLoading else { return }
    if hasUnsavedEntry { confirmingDiscard = true } else { closeForm() }
  }

  func closeForm() {
    if let onFinish { onFinish() } else { finished = true }
  }

  var primaryActionKey: LocalizedStringKey {
    if editingRecord != nil { return "entry.preview.action" }
    return draft.canCompleteTransaction ? "entry.preview.action" : "entry.saveDraft"
  }

  /// Applies a previewed value that the store accepted, keeping the change notification from
  /// clearing the saved state.
  func applyAccepted(_ accepted: ManualEntry.Draft) {
    currentDraftID = nil
    currentDraftRevision = nil
    suppressDraftChangeReset = draft != accepted
    draft = accepted
    savedDraft = false
    saved = true
    completionNeedsReview = false
    diagnostics.record(editingRecord == nil ? .transactionRecorded : .transactionEdited)
    onDraftsChanged?()
    onTransactionSaved?()
  }

  func dismissKeyboard() {
    resignKeyboard()
    amountFocused = false
    detailFocus = nil
  }

  func primaryAction() {
    // The result of saving appears below the fields, where the keyboard would hide it.
    dismissKeyboard()
    completionNeedsReview = false
    guard
      currentDraftID == nil
        || currentDraftID.flatMap({ store.draft(id: $0)?.revision }) == currentDraftRevision
    else {
      previewStale = true
      return
    }
    if editingRecord != nil {
      openPreview()
      return
    }
    if draft.canCompleteTransaction {
      do {
        if let dup = try store.assessManualDuplicate(
          for: draft, completingDraftID: currentDraftID)
        {
          duplicateState = dup
          selectedDuplicateCandidateID = dup.matches.count == 1 ? dup.matches.first?.id : nil
          duplicateNotice = nil
          return
        }
      } catch {
        self.error = .malformed
        return
      }
      openPreview()
    } else {
      saveDraft()
    }
  }

  /// Runs one write at a time, so a second tap cannot send the same entry twice.
  func write(_ work: @escaping () async -> Void) {
    guard !writing else { return }
    writing = true
    Task {
      await work()
      writing = false
    }
  }

  func saveDraft() {
    write { await performSaveDraft() }
  }

  func performSaveDraft() async {
    do {
      let record = try await store.writeDraft(
        draft, id: currentDraftID,
        expectedRevision: currentDraftRevision)
      currentDraftID = record.id
      currentDraftRevision = record.revision
      error = nil
      previewStale = false
      duplicateStaleMessage = nil
      savedDraft = true
      saved = false
      PrototypeHaptics.success()
      diagnostics.record(.transactionDraftSaved)
      onDraftsChanged?()
    } catch ManualEntry.StorageError.photoAlreadyCaptured {
      PrototypeHaptics.error()
      photoNotice = "entry.photo.alreadyImported"
    } catch {
      PrototypeHaptics.error()
      showStorageError(error)
      diagnostics.record(.transactionStorageFailed)
    }
  }

  func showStorageError(_ error: any Error) {
    storageErrorKey = ManualEntry.StorageError.messageKey(error)
    storageError = true
  }

  func deleteDraft(_ record: ManualEntry.DraftRecord) {
    write { await performDeleteDraft(record) }
  }

  private func performDeleteDraft(_ record: ManualEntry.DraftRecord) async {
    do {
      try await store.deleteDraft(record)
      PrototypeHaptics.warning()
      diagnostics.record(.transactionDraftDeleted)
      onDraftsChanged?()
      if currentDraftID == record.id {
        currentDraftID = nil
        currentDraftRevision = nil
        draft = .init()
        if let onFinish { onFinish() } else { draftsOnly = true }
      }
    } catch {
      PrototypeHaptics.error()
      showStorageError(error)
      diagnostics.record(.transactionStorageFailed)
    }
  }

  func loadDraft(_ record: ManualEntry.DraftRecord) {
    loadedDraftSnapshot = record.draft
    draft = record.draft
    lastSavedDraft = record.draft
    currentDraftID = record.id
    currentDraftRevision = record.revision
    error = nil
    previewStale = false
    duplicateStaleMessage = nil
    saved = false
    savedDraft = false
    store.cancelPreview()
    preview = nil
  }

  func draftSummary(_ draft: ManualEntry.Draft) -> String {
    let amount = draft.amountText.isEmpty ? "—" : "\(draft.amountText) \(draft.currency)"
    let meaning = locale.appString("entry.meaning.\(draft.meaning.rawValue)")
    return "\(amount) · \(meaning)"
  }

  func draftAccessibilityLabel(_ draft: ManualEntry.Draft) -> String {
    let itemTitle = locale.appString("entry.drafts.inbox.item")
    let trimmedAmount = draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
    let amount =
      trimmedAmount.isEmpty
      ? locale.appString("entry.value.notProvided")
      : "\(trimmedAmount) \(draft.currency)"
    let meaning = locale.appString("entry.meaning.\(draft.meaning.rawValue)")
    return "\(itemTitle), \(amount), \(meaning)"
  }

  func announceValidationError(_ message: String, focus: ErrorFocusField) {
    errorFocus = focus
    AccessibilityNotification.Announcement(message).post()
  }

  func openPreview() {
    do {
      let item = try store.makePreview(draft, completingDraftID: currentDraftID)
      error = nil
      previewStale = false
      completionNeedsReview = false
      duplicateStaleMessage = nil
      preview = item
    } catch ManualEntry.PreviewError.incompleteForTransaction {
      // The completion gate and preview validation must agree; surface the
      // review state rather than silently saving a draft under a completion action.
      completionNeedsReview = true
    } catch let validation as AmountInput.ValidationError {
      error = validation
    } catch {
      self.error = .malformed
    }
  }

  /// True while the form still holds exactly the draft that was just loaded, so the field
  /// onChange handlers do not mistake the load for a user edit.
  var isRestoringLoadedDraft: Bool {
    guard let loadedDraftSnapshot else { return false }
    return draft == loadedDraftSnapshot
  }

  func resetAmount() {
    draft.refreshAmount()
    error = nil
  }

  func errorKey(_ error: AmountInput.ValidationError) -> String {
    switch error {
    case .unsupportedCurrency: "entry.error.currency"
    case .malformed: "entry.error.malformed"
    case .signNotAllowed: "entry.error.sign"
    case .excessivePrecision: "entry.error.precision"
    case .overflow: "entry.error.overflow"
    }
  }

}
