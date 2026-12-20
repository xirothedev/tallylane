#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  /// Available only through an explicit DEBUG launch argument; the store is in-memory.
  struct SyntheticManualEntryView: View {
    @Environment(LocalDiagnostics.self) var diagnostics
    @Environment(\.locale) var locale
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.horizontalSizeClass) var horizontalSizeClass

    /// `store` may be shared with the prototype shell so saved drafts stay reachable after this
    /// form closes.
    ///
    /// `draftID` reopens one saved draft and `draftsOnly` starts on the filtered draft list.
    init(
      store: SyntheticManualEntry.MemoryStore = SyntheticManualEntry.MemoryStore(),
      draftID: UUID? = nil,
      record: SyntheticManualEntry.Record? = nil,
      draftsOnly: Bool = false,
      fromPhoto: Bool = false,
      onDraftsChanged: (() -> Void)? = nil,
      onTransactionSaved: (() -> Void)? = nil,
      onFinish: (() -> Void)? = nil
    ) {
      self.onDraftsChanged = onDraftsChanged
      self.onTransactionSaved = onTransactionSaved
      self.onFinish = onFinish
      self.fromPhoto = fromPhoto
      editingRecord = record
      var initialStore = store
      var initialDraft = record?.draft ?? SyntheticManualEntry.Draft(convention: .preferred)
      var initialDraftID: UUID?
      var initialDraftRevision: UUID?
      var initialDraftsOnly = draftsOnly
      #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let draftID, let record = store.draft(id: draftID) {
          initialDraft = record.draft
          initialDraftID = record.id
          initialDraftRevision = record.revision
          initialDraftsOnly = false
        } else if arguments.contains("--synthetic-duplicate-source-clear-seed")
          || arguments.contains("--synthetic-duplicate-seed")
        {
          do {
            let seeded =
              arguments.contains("--synthetic-duplicate-source-clear-seed")
              ? try SyntheticManualEntry.makeSourceClearSeed()
              : try SyntheticManualEntry.makeDuplicateOverwriteSeed()
            initialStore = seeded.0
            initialDraft = seeded.1
          } catch {
            // A UI-test seed failed; use the empty synthetic store so the test
            // fails on missing content instead of crashing the app.
          }
        }
      #endif
      _store = State(initialValue: initialStore)
      _draft = State(initialValue: initialDraft)
      _lastSavedDraft = State(initialValue: initialDraft)
      _unmodifiedPhotoDate = State(initialValue: initialDraft.date)
      _currentDraftID = State(initialValue: initialDraftID)
      _currentDraftRevision = State(initialValue: initialDraftRevision)
      _draftsOnly = State(initialValue: initialDraftsOnly)
    }
    let onDraftsChanged: (() -> Void)?
    let onTransactionSaved: (() -> Void)?
    let onFinish: (() -> Void)?
    let fromPhoto: Bool
    let editingRecord: SyntheticManualEntry.Record?
    @State var draft: SyntheticManualEntry.Draft
    @State var lastSavedDraft: SyntheticManualEntry.Draft
    @State var confirmingDiscard = false
    @FocusState var detailFocus: DetailField?
    enum DetailField { case category, note, account, source }
    @State var store: SyntheticManualEntry.MemoryStore
    @State var preview: SyntheticManualEntry.Preview?
    @State var error: AmountInput.ValidationError?
    @State var previewStale = false
    @State var finished = false
    @State var saved = false
    @State var savedDraft = false
    @State var editingDate = false
    @State var choosingMeaning = false
    @State var currentDraftID: UUID?
    @State var currentDraftRevision: UUID?
    @State var deletingDraft: SyntheticManualEntry.DraftRecord?
    @State var storageError = false
    @State var suppressDraftChangeReset = false
    @State var loadedDraftSnapshot: SyntheticManualEntry.Draft?
    @State var duplicateState: SyntheticManualEntry.DuplicateReviewState?
    @State var overwritePreview: SyntheticManualEntry.OverwritePreview?
    @State var selectedDuplicateCandidateID: UUID?
    @State var duplicateNotice: String?
    @State var duplicateStaleMessage: String?
    @State var completionNeedsReview = false
    @State var contextExpanded = false
    @State var draftsOnly: Bool
    @State var openedPhotoPicker = false
    @State var pickingPhoto = false
    @State var photoSelection: PhotosPickerItem?
    @State var photoPreview: CGImage?
    @Environment(\.accessibilityReduceMotion) var reducePhotoMotion
    @State var photoLoading = false
    @State var photoNotice: LocalizedStringKey?
    @State var unmodifiedPhotoDate: Date

    /// Classifies preview acceptance failures so an incomplete review is not reported as a
    /// malformed amount.
    enum PreviewAcceptanceFailure: Equatable {
      case stale
      case incomplete
      case validation(AmountInput.ValidationError)
      case unknown

      init(_ error: Error) {
        switch error {
        case SyntheticManualEntry.PreviewError.stale: self = .stale
        case SyntheticManualEntry.PreviewError.incompleteForTransaction:
          self = .incomplete
        case let validation as AmountInput.ValidationError: self = .validation(validation)
        default: self = .unknown
        }
      }
    }
    enum ErrorFocusField: Hashable {
      case previewStale, validationError, duplicateStale, incomplete, duplicateNotice
    }
    @FocusState var amountFocused: Bool
    @AccessibilityFocusState var errorFocus: ErrorFocusField?

    var body: some View {
      if finished {
        AppShell(draftStore: store)
      } else {
        entryScreen
      }
    }
  }

#endif
