#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI
  import UIKit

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
    @State var amountFocused = false
    @AccessibilityFocusState var errorFocus: ErrorFocusField?

    var body: some View {
      if finished {
        AppShell(draftStore: store)
      } else {
        entryScreen
      }
    }
  }

  /// Formats thousands as the user types without letting SwiftUI rewrite the field
  /// and drop the next keystroke.
  struct GroupedAmountField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isFocused: Binding<Bool>
    var format: (String) -> String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
      let field = UITextField()
      field.delegate = context.coordinator
      field.keyboardType = .numbersAndPunctuation
      field.returnKeyType = .done
      field.textAlignment = .right
      field.font = UIFont.preferredFont(forTextStyle: .body)
      field.adjustsFontForContentSizeCategory = true
      field.autocorrectionType = .no
      field.accessibilityIdentifier = "entry.amount"
      field.setContentHuggingPriority(.defaultLow, for: .horizontal)
      field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      field.addTarget(
        context.coordinator, action: #selector(Coordinator.editingChanged), for: .editingChanged)
      return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
      context.coordinator.parent = self
      field.placeholder = placeholder
      if field.text != text { field.text = text }
      let focused = isFocused.wrappedValue
      if focused != field.isFirstResponder, focused || context.coordinator.wasFocused {
        // Changing the first responder inside a view update can put SwiftUI in an endless cycle.
        let coordinator = context.coordinator
        Task { @MainActor in coordinator.applyFocus(to: field) }
      }
      context.coordinator.wasFocused = focused
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
      var parent: GroupedAmountField
      var wasFocused = false
      init(_ parent: GroupedAmountField) { self.parent = parent }

      func applyFocus(to field: UITextField) {
        if parent.isFocused.wrappedValue {
          if !field.isFirstResponder { field.becomeFirstResponder() }
        } else if field.isFirstResponder {
          field.resignFirstResponder()
        }
      }

      @objc func editingChanged(_ field: UITextField) {
        apply(field.text ?? "", to: field)
      }

      func textFieldDidBeginEditing(_ textField: UITextField) {
        if !parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = true }
      }

      func textFieldDidEndEditing(_ textField: UITextField) {
        if parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = false }
      }

      func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        parent.isFocused.wrappedValue = false
        textField.resignFirstResponder()
        return true
      }

      private func apply(_ raw: String, to field: UITextField) {
        let formatted = parent.format(raw)
        if field.text != formatted {
          let caret =
            field.selectedTextRange.map {
              field.offset(from: field.beginningOfDocument, to: $0.end)
            } ?? raw.count
          field.text = formatted
          let offset = GroupedAmountField.caret(afterFormatting: raw, at: caret, to: formatted)
          if let position = field.position(from: field.beginningOfDocument, offset: offset) {
            field.selectedTextRange = field.textRange(from: position, to: position)
          }
        }
        if parent.text != formatted { parent.text = formatted }
      }
    }

    /// Keeps the caret beside the digit just edited: the same digits stay to its right.
    ///
    /// Around a separator the caret stays with the character it followed.
    static func caret(afterFormatting raw: String, at caret: Int, to formatted: String) -> Int {
      let trailingDigits = raw.dropFirst(caret).count(where: \.isNumber)
      let followsDigit = raw.prefix(caret).last?.isNumber ?? false
      let characters = Array(formatted)
      var offset = characters.count
      var digits = 0
      while digits < trailingDigits, offset > 0 {
        offset -= 1
        if characters[offset].isNumber { digits += 1 }
      }
      while followsDigit, offset > 0, !characters[offset - 1].isNumber { offset -= 1 }
      return offset
    }
  }

#endif
