#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI
  import UIKit

  /// Available only through an explicit DEBUG launch argument; the store is in-memory.
  struct SyntheticManualEntryView: View {
    @Environment(LocalDiagnostics.self) private var diagnostics
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// `store` may be shared with the prototype shell so saved drafts stay
    /// reachable after this form closes. `draftID` reopens one saved draft and
    /// `draftsOnly` starts on the filtered draft list.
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
    private let onDraftsChanged: (() -> Void)?
    private let onTransactionSaved: (() -> Void)?
    private let onFinish: (() -> Void)?
    private let fromPhoto: Bool
    private let editingRecord: SyntheticManualEntry.Record?
    @State private var draft: SyntheticManualEntry.Draft
    @State private var lastSavedDraft: SyntheticManualEntry.Draft
    @State private var confirmingDiscard = false
    @FocusState private var detailFocus: DetailField?
    private enum DetailField { case category, note, account, source }
    @State private var store: SyntheticManualEntry.MemoryStore
    @State private var preview: SyntheticManualEntry.Preview?
    @State private var error: AmountInput.ValidationError?
    @State private var previewStale = false
    @State private var finished = false
    @State private var saved = false
    @State private var savedDraft = false
    @State private var editingDate = false
    @State private var choosingMeaning = false
    @State private var currentDraftID: UUID?
    @State private var currentDraftRevision: UUID?
    @State private var deletingDraft: SyntheticManualEntry.DraftRecord?
    @State private var storageError = false
    @State private var suppressDraftChangeReset = false
    @State private var loadedDraftSnapshot: SyntheticManualEntry.Draft?
    @State private var duplicateState: SyntheticManualEntry.MemoryStore.DuplicateReviewState?
    @State private var overwritePreview: SyntheticManualEntry.MemoryStore.OverwritePreview?
    @State private var selectedDuplicateCandidateID: UUID?
    @State private var duplicateNotice: String?
    @State private var duplicateStaleMessage: String?
    @State private var completionNeedsReview = false
    @State private var contextExpanded = false
    @State private var draftsOnly: Bool
    @State private var openedPhotoPicker = false
    @State private var pickingPhoto = false
    @State private var photoSelection: PhotosPickerItem?
    @State private var photoPreview: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reducePhotoMotion
    @State private var photoLoading = false
    @State private var photoNotice: LocalizedStringKey?
    @State private var unmodifiedPhotoDate: Date

    /// Classifies preview acceptance failures so an incomplete review is not
    /// reported as a malformed amount.
    enum PreviewAcceptanceFailure: Equatable {
      case stale
      case incomplete
      case validation(AmountInput.ValidationError)
      case unknown

      init(_ error: Error) {
        switch error {
        case SyntheticManualEntry.MemoryStore.PreviewError.stale: self = .stale
        case SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction:
          self = .incomplete
        case let validation as AmountInput.ValidationError: self = .validation(validation)
        default: self = .unknown
        }
      }
    }
    private enum ErrorFocusField: Hashable {
      case previewStale, validationError, duplicateStale, incomplete, duplicateNotice
    }
    @State private var amountFocused = false
    @AccessibilityFocusState private var errorFocus: ErrorFocusField?

    var body: some View {
      if finished {
        AppShell(draftStore: store)
      } else {
        NavigationStack {
          Form {
            if draftsOnly {
              draftsOnlySection
            } else {
              Section {
                Label("entry.synthetic.notice", systemImage: "flask")
                if !store.isDurable {
                  Text("entry.synthetic.detail").font(.footnote).foregroundStyle(.secondary)
                }
              }
              if fromPhoto || photoPreview != nil || photoNotice != nil || photoLoading {
                photoSection
              }
              Group {
                amountSection
                choicesSection
                detailsSection
                draftStatusSection
                actionSection
              }
              .disabled(photoLoading)
              if editingRecord == nil, onFinish == nil {
                draftItemsSection
                debugRecordsSection
              }
            }
          }
          .scrollDismissesKeyboard(.interactively)
          .safeAreaInset(edge: .bottom) {
            if !draftsOnly && (amountFocused || detailFocus != nil) {
              ComposerToolStrip {
                if fromPhoto {
                  Button("chat.photo.add", systemImage: "photo") { pickingPhoto = true }
                    .disabled(photoLoading)
                }
                Button("entry.date", systemImage: "calendar") {
                  amountFocused = false
                  detailFocus = nil
                  editingDate = true
                }
                Button("entry.category.section", systemImage: "tag") { detailFocus = .category }
                Button("composer.keyboard.hide", systemImage: "keyboard.chevron.compact.down") {
                  amountFocused = false
                  detailFocus = nil
                }
                .accessibilityIdentifier("entry.keyboard.hide")
              }
              .labelStyle(.iconOnly)
            }
          }
          .photosPicker(isPresented: $pickingPhoto, selection: $photoSelection, matching: .images)
          .sheet(isPresented: $choosingMeaning) {
            NavigationStack {
              List { meaningOptions }
                .navigationTitle("entry.meaning")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                  ToolbarItem(placement: .cancellationAction) {
                    Button("entry.cancel") { choosingMeaning = false }
                  }
                }
            }
          }
          .task {
            guard fromPhoto, !openedPhotoPicker else { return }
            openedPhotoPicker = true
            pickingPhoto = true
          }
          .task(id: photoSelection) { await readSelectedPhoto() }
          .composerToolbar(
            editingRecord == nil ? "entry.title" : "transaction.edit",
            cancellationID: "entry.cancel", onCancel: requestClose
          ) {
            if !draftsOnly {
              Button(primaryActionKey, action: primaryAction)
                .fontWeight(.semibold)
                .accessibilityIdentifier("entry.primaryAction")
                .disabled(photoLoading || (editingRecord != nil && !draft.canCompleteTransaction))
            }
          }
          .composerDiscardConfirmation($confirmingDiscard) { closeForm() }
          .onChange(of: saved) { _, saved in if saved { lastSavedDraft = draft } }
          .onChange(of: savedDraft) { _, saved in if saved { lastSavedDraft = draft } }
          .onChange(of: draft.amountText) { _, _ in
            if !isRestoringLoadedDraft { resetAmount() }
          }
          .onChange(of: draft.currency) { _, _ in
            if !isRestoringLoadedDraft { resetAmount() }
          }
          .onChange(of: draft.convention) { _, _ in
            if !isRestoringLoadedDraft { resetAmount() }
          }
          .onChange(of: draft.category) { old, new in
            if !isRestoringLoadedDraft { draft.categoryConfirmed = false }
            #if DEBUG
              if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
                store.traceDraft(field: "category", oldLen: old.count, newLen: new.count)
              }
            #endif
          }
          .onChange(of: draft.source) { old, new in
            #if DEBUG
              if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
                store.traceDraft(field: "source", oldLen: old.count, newLen: new.count)
              }
            #endif
          }
          .onChange(of: draft) { _, _ in
            if suppressDraftChangeReset {
              suppressDraftChangeReset = false
            } else {
              saved = false
              savedDraft = false
            }
            completionNeedsReview = false
            if preview != nil {
              store.cancelPreview()
              preview = nil
              previewStale = true
            }
          }
          .confirmationDialog(
            "transaction.draft.delete.confirm",
            isPresented: Binding(
              get: { deletingDraft != nil }, set: { if !$0 { deletingDraft = nil } }),
            titleVisibility: .visible, presenting: deletingDraft
          ) { record in
            Button("transaction.draft.delete", role: .destructive) { deleteDraft(record) }
              .accessibilityIdentifier("entry.draft.delete.confirm")
            Button("action.cancel", role: .cancel) {}
          }
          .alert("transaction.storage.error", isPresented: $storageError) {
            Button("action.done", role: .cancel) {}
          }
          .entryPreview(
            item: $preview, fullScreen: horizontalSizeClass == .regular,
            onDismiss: { store.cancelPreview() }
          ) { item in
            SyntheticEntryPreview(
              draft: item.draft, durable: store.isDurable,
              isCorrection: editingRecord != nil
            ) {
              do {
                let accepted: SyntheticManualEntry.Draft
                if let editingRecord {
                  accepted = try store.editRecord(editingRecord, with: item.draft)
                } else {
                  accepted = try store.accept(
                    item, currentDraft: draft, completingDraftID: currentDraftID)
                }
                preview = nil
                PrototypeHaptics.success()
                applyAccepted(accepted)
              } catch LedgerRepository.RepositoryError.photoAlreadyCaptured {
                preview = nil
                PrototypeHaptics.error()
                photoNotice = "entry.photo.alreadyImported"
              } catch {
                preview = nil
                PrototypeHaptics.error()
                switch PreviewAcceptanceFailure(error) {
                case .stale: previewStale = true
                case .incomplete: completionNeedsReview = true
                case .validation(let validation): self.error = validation
                case .unknown: storageError = true
                }
              }
            }
          }
          .sheet(isPresented: $editingDate) {
            NavigationStack {
              Form {
                DatePicker(
                  "entry.date", selection: $draft.date,
                  displayedComponents: [.date, .hourAndMinute]
                )
                .environment(\.timeZone, TimeZone(identifier: draft.timeZoneID) ?? .current)
                .accessibilityIdentifier("entry.date.picker")
              }
              .navigationTitle("entry.date")
              .navigationBarTitleDisplayMode(.inline)
              .accessibilityAction(.escape) { editingDate = false }
            }
            .presentationDragIndicator(.visible)
          }
          .sheet(
            isPresented: Binding(
              get: { duplicateState != nil },
              set: {
                if !$0 {
                  if overwritePreview == nil { store.cancelDuplicateReview() }
                  duplicateState = nil
                  duplicateNotice = nil
                  selectedDuplicateCandidateID = nil
                }
              })
          ) {
            if let dup = duplicateState {
              NavigationStack {
                Form {
                  Section {
                    Label("entry.duplicate.title", systemImage: "exclamationmark.triangle")
                      .foregroundStyle(.orange)
                    Text("entry.duplicate.message").font(.footnote).foregroundStyle(.secondary)
                  }
                  Section("entry.duplicate.candidates") {
                    ForEach(dup.matches) { match in
                      Button {
                        selectedDuplicateCandidateID = match.id
                      } label: {
                        HStack(alignment: .top) {
                          VStack(alignment: .leading, spacing: 2) {
                            Text(candidateSummary(match))
                              .foregroundStyle(.primary)
                            Text(candidateDetails(match))
                              .font(.footnote)
                              .foregroundStyle(.secondary)
                          }
                          Spacer()
                          if selectedDuplicateCandidateID == match.id {
                            Image(systemName: "checkmark")
                              .accessibilityHidden(true)
                          }
                        }
                      }
                      .accessibilityAddTraits(
                        selectedDuplicateCandidateID == match.id ? .isSelected : []
                      )
                      .accessibilityIdentifier("entry.duplicate.candidate.\(match.id.uuidString)")
                    }
                  }
                  if let duplicateNotice {
                    Section {
                      Text(duplicateNotice)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .accessibilityFocused($errorFocus, equals: .duplicateNotice)
                    }
                  }
                  Section {
                    Button("entry.duplicate.overwritePreview") {
                      guard let selected = selectedDuplicateCandidateID else {
                        let notice = locale.appString("entry.duplicate.selectCandidate")
                        duplicateNotice = notice
                        errorFocus = .duplicateNotice
                        AccessibilityNotification.Announcement(notice).post()
                        return
                      }
                      do {
                        let op = try store.makeOverwritePreview(
                          dup, candidateID: selected, currentDraft: draft)
                        duplicateNotice = nil
                        overwritePreview = op
                        duplicateState = nil
                      } catch {
                        applyDuplicateStale()
                      }
                    }
                    .accessibilityIdentifier("entry.duplicate.overwrite")
                    Button("entry.duplicate.addSeparately") {
                      do {
                        let accepted = try store.addSeparately(
                          dup, currentDraft: draft, completingDraftID: currentDraftID)
                        duplicateState = nil
                        duplicateNotice = nil
                        duplicateStaleMessage = nil
                        applyAccepted(accepted)
                      } catch {
                        applyDuplicateStale()
                      }
                    }
                    .accessibilityIdentifier("entry.duplicate.addSeparately")
                    Button("entry.duplicate.cancel", role: .cancel) {
                      store.cancelDuplicateReview()
                      duplicateState = nil
                      duplicateNotice = nil
                    }
                    .accessibilityIdentifier("entry.duplicate.cancel")
                  } footer: {
                    Text("entry.duplicate.addSeparately.warning").font(.footnote)
                  }
                }
                .navigationTitle("entry.duplicate.reviewTitle")
                .navigationBarTitleDisplayMode(.inline)
              }
            }
          }
          .sheet(item: $overwritePreview, onDismiss: dismissOverwritePreview) { preview in
            NavigationStack {
              Form {
                Section("entry.duplicate.before") {
                  overwriteFields(preview.beforeDraft, prefix: "before")
                }
                Section("entry.duplicate.after") {
                  overwriteFields(preview.afterDraft, prefix: "after")
                }
                Section {
                  Text("entry.duplicate.overwriteHistoryNote").font(.footnote).foregroundStyle(
                    .secondary)
                }
              }
              .navigationTitle("entry.duplicate.overwritePreviewTitle")
              .navigationBarTitleDisplayMode(.inline)
              .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                  Button("action.cancel") {
                    store.cancelOverwritePreview()
                    store.cancelDuplicateReview()
                    overwritePreview = nil
                  }
                  .accessibilityIdentifier("entry.duplicate.overwrite.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                  Button("entry.duplicate.overwriteConfirm") {
                    do {
                      let accepted = try store.commitOverwrite(
                        preview, currentDraft: draft, completingDraftID: currentDraftID)
                      overwritePreview = nil
                      duplicateState = nil
                      duplicateNotice = nil
                      duplicateStaleMessage = nil
                      applyAccepted(accepted)
                    } catch {
                      applyDuplicateStale()
                    }
                  }
                  .accessibilityIdentifier("entry.duplicate.overwrite.confirm")
                }
              }
            }
          }
        }
        .confirmSheetDiscard(when: hasUnsavedEntry, blocked: photoLoading, onAttempt: requestClose)
      }
    }

    private var photoSection: some View {
      Section {
        if photoLoading {
          Color.clear.frame(height: 182)
            .frame(maxWidth: .infinity)
            .overlay {
              if let photoPreview {
                Image(decorative: photoPreview, scale: 1)
                  .resizable().scaledToFill()
                  .blur(radius: 12)
                  .overlay(.black.opacity(0.42))
                  .accessibilityHidden(true)
              }
            }
            .clipped()
            .background(PrototypeTheme.raised)
            .clipShape(.rect(cornerRadius: 16))
            .overlay {
              VStack(spacing: 8) {
                ProgressView()
                Text("chat.photo.reading")
                  .font(.footnote.weight(.medium))
              }
              .padding(.horizontal, 16)
              .padding(.vertical, 12)
              .background(
                .regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous)
              )
              .accessibilityElement(children: .combine)
              .accessibilityLabel(Text("chat.photo.reading"))
              .accessibilityIdentifier("entry.photo.loading")
            }
            .transition(.opacity)
        } else if let photoPreview {
          HStack(spacing: 12) {
            Image(decorative: photoPreview, scale: 1)
              .resizable()
              .scaledToFit()
              .frame(width: 52, height: 60)
              .clipShape(.rect(cornerRadius: 7))
              .accessibilityHidden(true)
            Text("entry.photo.source")
              .font(.subheadline.weight(.medium))
              .accessibilityIdentifier("entry.photo.preview")
            Spacer(minLength: 0)
            Button {
              pickingPhoto = true
            } label: {
              Image(systemName: "arrow.trianglehead.clockwise")
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("chat.photo.replace"))
            .accessibilityIdentifier("entry.photo.pick")
          }
        } else {
          Button("chat.photo.add", systemImage: "photo") { pickingPhoto = true }
            .accessibilityIdentifier("entry.photo.pick")
        }
        if let photoNotice {
          Text(photoNotice)
            .font(.footnote)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .accessibilityIdentifier("entry.photo.notice")
        }
      }
      .animation(reducePhotoMotion ? nil : .smooth(duration: 0.32), value: photoLoading)
      .privacySensitive()
    }

    private func readSelectedPhoto() async {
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
        guard let data = try await selection.loadTransferable(type: Data.self),
          let image = await Task.detached(
            priority: .userInitiated,
            operation: {
              AgentPhotoReview.image(from: data)
            }
          ).value
        else {
          if !Task.isCancelled { photoNotice = "chat.photo.failure" }
          return
        }
        try Task.checkCancellation()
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
        let fingerprint = AgentPhotoReview.fingerprint(for: data)
        try store.refreshFromRepository()
        if store.records.contains(where: {
          $0.draft.photoFingerprints?.contains(fingerprint) == true
        }) {
          photoPreview = nil
          photoNotice = "shortcuts.photo.alreadyReviewed"
          return
        }
        if let existing = store.drafts.first(where: {
          $0.id != currentDraftID && $0.draft.photoFingerprints?.contains(fingerprint) == true
        }) {
          if draft == lastSavedDraft, currentDraftID == nil, editingRecord == nil {
            loadDraft(existing)
          }
          photoPreview = nil
          photoNotice = "entry.photo.existingDraft"
          return
        }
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
      } catch {
        if !Task.isCancelled {
          photoPreview = nil
          photoNotice = "chat.photo.failure"
        }
      }
    }

    private var amountSection: some View {
      Section {
        VStack(alignment: .leading, spacing: 4) {
          AmountRowLayout(stack: dynamicTypeSize.isAccessibilitySize) {
            HStack(spacing: 3) {
              Text("entry.amount.section")
              Text("*").foregroundStyle(requiredMarkerColor).accessibilityHidden(true)
            }
            GroupedAmountField(
              text: $draft.amountText,
              placeholder: amountPlaceholder,
              isFocused: $amountFocused,
              format: { Self.groupedAmount($0, draft: draft) }
            )
            .onChange(of: draft.currency) { _, _ in
              draft.amountText = Self.groupedAmount(draft.amountText, draft: draft)
            }
            .onAppear {
              let formatted = Self.groupedAmount(draft.amountText, draft: draft)
              guard formatted != draft.amountText else { return }
              let previous = draft.amountText
              draft.amountText = formatted
              if lastSavedDraft.amountText == previous {
                lastSavedDraft.amountText = formatted
              }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
            .accessibilityLabel(Text("entry.amount.required"))
            .accessibilityIdentifier("entry.amount")
            (draft.amountText.isEmpty
              ? Text("entry.amount.label") : Text(verbatim: draft.amountText))
              .fixedSize()
              .hidden()
              .accessibilityHidden(true)
          }
          if !draft.amountText.isEmpty {
            ViewThatFits(in: .horizontal) {
              Text(verbatim: draft.amountText)
                .fixedSize()
                .hidden()
                .frame(height: 0)
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.amount.fullValue").font(.caption).foregroundStyle(.secondary)
                Text(verbatim: draft.amountText).fixedSize(horizontal: false, vertical: true)
              }
            }
            .accessibilityHidden(true)
          }
        }
        Picker("entry.currency", selection: $draft.currency) {
          Text("VND").tag("VND")
          Text("USD").tag("USD")
        }
        .sensoryFeedback(.selection, trigger: draft.currency)
        .accessibilityIdentifier("entry.currency")
        if let error {
          Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityIdentifier("entry.amount.error")
        }
      }
    }

    private var choicesSection: some View {
      Section {
        Menu {
          ForEach(SyntheticManualEntry.Direction.allCases, id: \.self) { value in
            Button {
              draft.selectDirection(value)
              PrototypeHaptics.selection()
            } label: {
              Text(LocalizedStringKey("entry.direction." + value.rawValue))
            }
            .accessibilityAddTraits(draft.direction == value ? .isSelected : [])
            .accessibilityIdentifier("entry.direction.choice.\(value.rawValue)")
          }
        } label: {
          choiceLabel("entry.direction", value: "entry.direction." + draft.direction.rawValue)
        }
        .tint(.primary)
        .accessibilityIdentifier("entry.direction")
        .accessibilityValue(
          Text(
            draft.directionConfirmed
              ? "entry.status.selected"
              : (draft.direction == .unresolved
                ? "entry.status.unreviewed" : "entry.status.suggested")))

        Group {
          if dynamicTypeSize.isAccessibilitySize {
            Button {
              choosingMeaning = true
            } label: {
              choiceLabel("entry.meaning", value: "entry.meaning." + draft.meaning.rawValue)
            }
            .buttonStyle(.plain)
          } else {
            Menu {
              meaningOptions
            } label: {
              choiceLabel("entry.meaning", value: "entry.meaning." + draft.meaning.rawValue)
            }
          }
        }
        .tint(.primary)
        .accessibilityIdentifier("entry.meaning")
        .accessibilityValue(
          Text(
            draft.meaningConfirmed
              ? "entry.status.selected"
              : (draft.meaning == .unresolved
                ? "entry.status.unreviewed" : "entry.status.suggested")))
      }
    }

    private var meaningOptions: some View {
      ForEach(SyntheticManualEntry.Meaning.allCases, id: \.self) { value in
        Button {
          draft.selectMeaning(value)
          choosingMeaning = false
          PrototypeHaptics.selection()
        } label: {
          Text(LocalizedStringKey("entry.meaning." + value.rawValue))
        }
        .accessibilityAddTraits(draft.meaning == value ? .isSelected : [])
        .accessibilityIdentifier("entry.meaning.choice.\(value.rawValue)")
      }
    }

    private func choiceLabel(_ title: LocalizedStringKey, value: String) -> some View {
      ViewThatFits(in: .horizontal) {
        HStack {
          Text(title).foregroundStyle(.primary)
          Spacer(minLength: 8)
          choiceValue(value)
        }
        VStack(alignment: .leading, spacing: 6) {
          Text(title).foregroundStyle(.primary)
          choiceValue(value)
        }
      }
    }

    private func choiceValue(_ value: String) -> some View {
      HStack(spacing: 6) {
        Text(LocalizedStringKey(value)).foregroundStyle(.primary)
        Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    }

    private var detailsSection: some View {
      Section {
        TextField("entry.category.placeholder", text: $draft.category)
          .focused($detailFocus, equals: .category)
          .accessibilityLabel(Text("entry.category.section"))
          .accessibilityIdentifier("entry.category")
        TextField("entry.note", text: $draft.note, axis: .vertical)
          .focused($detailFocus, equals: .note)
          .accessibilityLabel(Text("entry.note"))
          .accessibilityIdentifier("entry.note")
        Button {
          editingDate = true
        } label: {
          ViewThatFits(in: .horizontal) {
            HStack {
              Text("entry.date")
              Spacer(minLength: 8)
              dateValue
            }
            VStack(alignment: .leading, spacing: 4) {
              Text("entry.date")
              dateValue
            }
          }
          .foregroundStyle(.primary)
        }
        .accessibilityIdentifier("entry.date.edit")
        DisclosureGroup(isExpanded: $contextExpanded) {
          TextField("entry.account", text: $draft.account)
            .focused($detailFocus, equals: .account)
            .accessibilityLabel(Text("entry.account"))
            .accessibilityIdentifier("entry.account")
          TextField("entry.source", text: $draft.source)
            .focused($detailFocus, equals: .source)
            .accessibilityLabel(Text("entry.source"))
            .accessibilityIdentifier("entry.source")
          Text("entry.context.help").font(.footnote).foregroundStyle(.secondary)
        } label: {
          Text("entry.context.section")
            .accessibilityIdentifier("entry.context.disclosure")
        }
      }
    }

    private var dateValue: some View {
      Text(verbatim: draft.dateText(locale: locale))
        .foregroundStyle(.primary)
    }

    private var requiredMarkerColor: Color {
      colorScheme == .dark ? .red : Color(red: 0.7, green: 0.1, blue: 0.08)
    }

    private var draftStatusSection: some View {
      Section {
        if saved {
          Label("entry.saved", systemImage: "checkmark.circle")
            .accessibilityIdentifier("entry.saved")
        }
        if savedDraft {
          Label(
            store.isDurable ? "entry.draft.savedOnDevice" : "entry.draft.saved",
            systemImage: "tray.and.arrow.down"
          )
          .accessibilityIdentifier("entry.draft.saved")
        }
        if currentDraftID != nil {
          Text(store.isDurable ? "entry.draft.editingOnDevice" : "entry.draft.editing")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
    }

    private var actionSection: some View {
      Section {
        if previewStale {
          Label("entry.preview.stale", systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .previewStale)
        }
        if let error {
          Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .validationError)
            .accessibilityIdentifier("entry.preview.error")
        }
        if let duplicateStaleMessage {
          Label(duplicateStaleMessage, systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .duplicateStale)
            .accessibilityIdentifier("entry.duplicate.staleMessage")
        }
        if completionNeedsReview {
          Label("entry.preview.incomplete", systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .incomplete)
            .accessibilityIdentifier("entry.preview.incomplete")
        }
        if let id = currentDraftID, let record = store.draft(id: id) {
          Button("transaction.draft.delete", systemImage: "trash", role: .destructive) {
            deletingDraft = record
          }
          .accessibilityIdentifier("entry.draft.delete")
        }
      }
      .onChange(of: error) { _, newError in
        if let newError {
          announceValidationError(
            locale.appString(String.LocalizationValue(errorKey(newError))), focus: .validationError)
        }
      }
      .onChange(of: completionNeedsReview) { _, needsReview in
        if needsReview {
          announceValidationError(
            locale.appString("entry.preview.incomplete"), focus: .incomplete)
        }
      }
      .onChange(of: previewStale) { _, stale in
        if stale {
          announceValidationError(
            locale.appString("entry.preview.stale"), focus: .previewStale)
        }
      }
      .onChange(of: duplicateStaleMessage) { _, message in
        if let message {
          announceValidationError(message, focus: .duplicateStale)
        }
      }
    }

    /// The filtered-to-drafts screen opened by the derived Work item.
    @ViewBuilder private var draftsOnlySection: some View {
      Section {
        Text("entry.drafts.work.summary").font(.footnote).foregroundStyle(.secondary)
      } header: {
        Text("entry.drafts.work.item")
      }
      if store.drafts.isEmpty {
        Section {
          Text("entry.drafts.empty")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("entry.drafts.empty")
        }
      } else {
        Section("entry.drafts.inbox.title") {
          ForEach(store.drafts) { record in
            Button {
              loadDraft(record)
              draftsOnly = false
            } label: {
              draftRow(record)
            }
            .accessibilityLabel(draftAccessibilityLabel(record.draft))
            .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
            .swipeActions(allowsFullSwipe: false) {
              Button("transaction.draft.delete", systemImage: "trash", role: .destructive) {
                deletingDraft = record
              }
            }
          }
        }
      }
      Section {
        Button("entry.drafts.new") { draftsOnly = false }
          .accessibilityIdentifier("entry.drafts.new")
      }
    }

    private func draftRow(_ record: SyntheticManualEntry.DraftRecord) -> some View {
      VStack(alignment: .leading, spacing: 2) {
        Text("entry.drafts.inbox.item")
          .foregroundStyle(.primary)
        Text(draftSummary(record.draft))
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var draftItemsSection: some View {
      Group {
        if store.hasDraftWorkItem {
          Section("entry.drafts.work.title") {
            Label {
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.drafts.work.item")
                Text("entry.drafts.work.summary").font(.footnote).foregroundStyle(.secondary)
              }
            } icon: {
              Image(systemName: "tray.full")
            }
            .accessibilityIdentifier("entry.drafts.workItem")
          }
          Section("entry.drafts.inbox.title") {
            ForEach(store.drafts) { record in
              Button {
                loadDraft(record)
              } label: {
                draftRow(record)
              }
              .accessibilityLabel(draftAccessibilityLabel(record.draft))
              .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
            }
          }
        }
      }
    }

    private var debugRecordsSection: some View {
      Group {
        #if DEBUG
          if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
            Section("entry.debug.trace") {
              let traceText = store.sourceTrace.joined(separator: "|")
              Text(traceText)
                .font(.caption2)
                .accessibilityIdentifier("entry.debug.sourceTrace")
                .accessibilityLabel(traceText)
                .accessibilityValue(traceText)
            }
          }
        #endif
        if !store.records.isEmpty {
          Section("entry.debug.records.title") {
            ForEach(store.records) { record in
              VStack(alignment: .leading, spacing: 2) {
                Text(recordDebugSummary(record))
                  .font(.footnote)
                  .accessibilityIdentifier("debug.record.\(record.id.uuidString)")
                Text(record.possibleDuplicateOf.map(\.uuidString).joined(separator: ","))
                  .font(.caption2)
                  .foregroundStyle(.secondary)
                  .accessibilityIdentifier("debug.record.links.\(record.id.uuidString)")
              }
            }
          }
        }
      }
    }

    private var hasUnsavedEntry: Bool {
      !draftsOnly && !saved && !savedDraft && draft != lastSavedDraft
    }

    private func requestClose() {
      guard !photoLoading else { return }
      if hasUnsavedEntry { confirmingDiscard = true } else { closeForm() }
    }

    private func closeForm() {
      if let onFinish { onFinish() } else { finished = true }
    }

    private var primaryActionKey: LocalizedStringKey {
      if editingRecord != nil { return "entry.preview.action" }
      return draft.canCompleteTransaction ? "entry.preview.action" : "entry.saveDraft"
    }

    /// Applies a previewed value that the store accepted, keeping the change
    /// notification from clearing the saved state.
    private func applyAccepted(_ accepted: SyntheticManualEntry.Draft) {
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

    private func dismissOverwritePreview() {
      store.cancelOverwritePreview()
    }

    private func applyDuplicateStale() {
      store.cancelOverwritePreview()
      store.cancelDuplicateReview()
      overwritePreview = nil
      duplicateState = nil
      duplicateNotice = nil
      duplicateStaleMessage = locale.appString("entry.duplicate.stale")
    }

    private func primaryAction() {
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

    private func saveDraft() {
      do {
        let record = try store.writeDraft(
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
      } catch LedgerRepository.RepositoryError.photoAlreadyCaptured {
        PrototypeHaptics.error()
        photoNotice = "entry.photo.alreadyImported"
      } catch {
        PrototypeHaptics.error()
        storageError = true
        diagnostics.record(.transactionStorageFailed)
      }
    }

    private func deleteDraft(_ record: SyntheticManualEntry.DraftRecord) {
      do {
        try store.deleteDraft(record)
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
        storageError = true
        diagnostics.record(.transactionStorageFailed)
      }
    }

    private func loadDraft(_ record: SyntheticManualEntry.DraftRecord) {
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

    private func draftSummary(_ draft: SyntheticManualEntry.Draft) -> String {
      let amount = draft.amountText.isEmpty ? "—" : "\(draft.amountText) \(draft.currency)"
      let meaning = locale.appString("entry.meaning.\(draft.meaning.rawValue)")
      return "\(amount) · \(meaning)"
    }

    private func draftAccessibilityLabel(_ draft: SyntheticManualEntry.Draft) -> String {
      let itemTitle = locale.appString("entry.drafts.inbox.item")
      let trimmedAmount = draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
      let amount =
        trimmedAmount.isEmpty
        ? locale.appString("entry.value.notProvided")
        : "\(trimmedAmount) \(draft.currency)"
      let meaning = locale.appString("entry.meaning.\(draft.meaning.rawValue)")
      return "\(itemTitle), \(amount), \(meaning)"
    }

    private func announceValidationError(_ message: String, focus: ErrorFocusField) {
      errorFocus = focus
      AccessibilityNotification.Announcement(message).post()
    }

    @ViewBuilder
    private func overwriteFields(_ d: SyntheticManualEntry.Draft, prefix: String) -> some View {
      let amount = formattedAmount(d)
      LabeledContent("entry.amount.section", value: amount)
        .accessibilityIdentifier("entry.overwrite.\(prefix).amount")
        .accessibilityValue(amount)
      LabeledContent(
        "entry.review.amountStatus",
        value: d.amountConfirmed
          ? locale.appString("entry.status.selected")
          : locale.appString("entry.status.unreviewed"))
      let dir = directionLabel(d.direction)
      LabeledContent("entry.direction", value: dir)
        .accessibilityIdentifier("entry.overwrite.\(prefix).direction")
        .accessibilityValue(dir)
      LabeledContent(
        "entry.review.directionStatus",
        value: confirmationLabel(
          confirmed: d.directionConfirmed, unresolved: d.direction == .unresolved))
      let meaning = meaningLabel(d.meaning)
      LabeledContent("entry.meaning", value: meaning)
        .accessibilityIdentifier("entry.overwrite.\(prefix).meaning")
        .accessibilityValue(meaning)
      LabeledContent(
        "entry.review.meaningStatus",
        value: confirmationLabel(
          confirmed: d.meaningConfirmed, unresolved: d.meaning == .unresolved))
      LabeledContent("entry.category.section", value: displayOptional(d.category))
        .accessibilityIdentifier("entry.overwrite.\(prefix).category")
        .accessibilityValue(accessibilityOptional(d.category))
      LabeledContent(
        "entry.review.categoryStatus",
        value: confirmationLabel(
          confirmed: d.categoryConfirmed,
          unresolved: d.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
      LabeledContent("entry.note", value: displayOptional(d.note))
        .accessibilityIdentifier("entry.overwrite.\(prefix).note")
        .accessibilityValue(accessibilityOptional(d.note))
      LabeledContent("entry.account", value: displayOptional(d.account))
        .accessibilityIdentifier("entry.overwrite.\(prefix).account")
        .accessibilityValue(accessibilityOptional(d.account))
      LabeledContent("entry.source", value: displayOptional(d.source))
        .accessibilityIdentifier("entry.overwrite.\(prefix).source")
        .accessibilityValue(accessibilityOptional(d.source))
      let date = d.dateText(locale: locale)
      LabeledContent("entry.date", value: date)
        .accessibilityIdentifier("entry.overwrite.\(prefix).date")
        .accessibilityValue(date)
    }

    private func formattedAmount(_ draft: SyntheticManualEntry.Draft) -> String {
      guard let parsed = try? draft.parsed(), case .suggested(let m) = parsed.amount else {
        let t = draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "—" : "\(t) \(draft.currency)"
      }
      return MinorUnitText.string(
        minorUnits: m.minorUnits, currencyCode: m.currencyCode, locale: locale)
    }

    private func directionLabel(_ direction: SyntheticManualEntry.Direction) -> String {
      switch direction {
      case .unresolved: return locale.appString("entry.direction.unresolved")
      case .inflow: return locale.appString("entry.direction.inflow")
      case .outflow: return locale.appString("entry.direction.outflow")
      }
    }

    private func meaningLabel(_ meaning: SyntheticManualEntry.Meaning) -> String {
      let key: String
      switch meaning {
      case .unresolved: key = "entry.meaning.unresolved"
      case .expense: key = "entry.meaning.expense"
      case .income: key = "entry.meaning.income"
      case .transfer: key = "entry.meaning.transfer"
      case .refund: key = "entry.meaning.refund"
      }
      return locale.appString(String.LocalizationValue(key))
    }

    private func confirmationLabel(confirmed: Bool, unresolved: Bool) -> String {
      if unresolved { return locale.appString("entry.status.unreviewed") }
      return confirmed
        ? locale.appString("entry.status.selected")
        : locale.appString("entry.status.suggested")
    }

    private var amountPlaceholder: String {
      let example = Self.groupedAmount("120000", draft: draft)
      return String(format: locale.appString("entry.amount.label"), locale: locale, example)
    }

    /// Groups a typed amount for the active convention. Leaves malformed text unchanged
    /// so validation can still reject it.
    static func groupedAmount(_ raw: String, draft: SyntheticManualEntry.Draft) -> String {
      let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { return raw }
      var sign = ""
      var body = trimmed
      if body.hasPrefix("-") || body.hasPrefix("+") {
        sign = String(body.removeFirst())
      }
      let grouping = draft.convention == .vietnamese ? "." : ","
      let decimal = draft.convention == .vietnamese ? "," : "."
      let parts = body.split(
        separator: Character(decimal), maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count <= 2 else { return raw }
      let whole = String(parts[0])
      let fraction = parts.count == 2 ? String(parts[1]) : nil
      let digits = whole.replacingOccurrences(of: grouping, with: "")
      guard !digits.isEmpty, digits.allSatisfy(\.isNumber) else { return raw }
      if let fraction, !fraction.allSatisfy(\.isNumber) { return raw }
      if draft.currency == "VND", fraction != nil { return raw }
      var grouped = ""
      for (offset, character) in digits.reversed().enumerated() {
        if offset > 0, offset.isMultiple(of: 3) { grouped.append(grouping) }
        grouped.append(character)
      }
      let integer = String(grouped.reversed())
      if let fraction { return sign + integer + decimal + fraction }
      if body.hasSuffix(decimal) { return sign + integer + decimal }
      return sign + integer
    }

    private func displayOptional(_ value: String) -> String {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? "—" : trimmed
    }

    /// Accessibility value for optional text: preserves the actual value, or a localized
    /// "Not provided" for blank values (visual display remains an em dash).
    private func accessibilityOptional(_ value: String) -> String {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? locale.appString("entry.value.notProvided") : trimmed
    }

    private func candidateSummary(_ match: SyntheticManualEntry.MemoryStore.DuplicateMatch)
      -> String
    {
      let amount = MinorUnitText.string(
        minorUnits: match.value.minorUnits, currencyCode: match.value.currencyCode, locale: locale)
      let dir = directionLabel(match.draft.direction)
      let meaning = meaningLabel(match.draft.meaning)
      return "\(amount) · \(dir) / \(meaning)"
    }

    private func recordDebugSummary(_ record: SyntheticManualEntry.Record) -> String {
      let amount = MinorUnitText.string(
        minorUnits: record.value.minorUnits, currencyCode: record.value.currencyCode, locale: locale
      )
      let note = record.draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
      let cat = record.draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
      let account = record.draft.account.trimmingCharacters(in: .whitespacesAndNewlines)
      let source = record.draft.source.trimmingCharacters(in: .whitespacesAndNewlines)
      let date = record.draft.dateText(locale: Locale(identifier: "en_US_POSIX"))
      return [
        "v=\(record.version)",
        "amount=\(amount)",
        "dir=\(record.value.direction.rawValue)",
        "meaning=\(record.value.meaning.rawValue)",
        "note=\(note.isEmpty ? "<empty>" : note)",
        "cat=\(cat.isEmpty ? "<empty>" : cat)",
        "account=\(account.isEmpty ? "<empty>" : account)",
        "source=\(source.isEmpty ? "<empty>" : source)",
        "tz=\(record.draft.timeZoneID)",
        "date=\(date)",
        "revisions=\(record.revisions.count)",
      ].joined(separator: " | ")
    }

    private func candidateDetails(_ match: SyntheticManualEntry.MemoryStore.DuplicateMatch)
      -> String
    {
      var parts: [String] = [match.draft.dateText(locale: locale)]
      let note = match.draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
      if !note.isEmpty { parts.append(note) }
      let cat = match.draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
      if !cat.isEmpty { parts.append(cat) }
      return parts.joined(separator: " · ")
    }

    private func openPreview() {
      do {
        let item = try store.makePreview(draft, completingDraftID: currentDraftID)
        error = nil
        previewStale = false
        completionNeedsReview = false
        duplicateStaleMessage = nil
        preview = item
      } catch SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction {
        // The completion gate and preview validation must agree; surface the
        // review state rather than silently saving a draft under a completion action.
        completionNeedsReview = true
      } catch let validation as AmountInput.ValidationError {
        error = validation
      } catch {
        self.error = .malformed
      }
    }

    /// True while the form still holds exactly the draft that was just loaded, so the
    /// field onChange handlers do not mistake the load for a user edit.
    private var isRestoringLoadedDraft: Bool {
      guard let loadedDraftSnapshot else { return false }
      return draft == loadedDraftSnapshot
    }

    private func resetAmount() {
      draft.refreshAmount()
      error = nil
    }

    private func errorKey(_ error: AmountInput.ValidationError) -> String {
      switch error {
      case .unsupportedCurrency: "entry.error.currency"
      case .malformed: "entry.error.malformed"
      case .signNotAllowed: "entry.error.sign"
      case .excessivePrecision: "entry.error.precision"
      case .overflow: "entry.error.overflow"
      }
    }

  }

  extension View {
    /// On wide layouts, keep the editable fields out of sight while reviewing the same values.
    @ViewBuilder fileprivate func entryPreview<Review: View>(
      item: Binding<SyntheticManualEntry.Preview?>, fullScreen: Bool,
      onDismiss: @escaping () -> Void,
      @ViewBuilder content: @escaping (SyntheticManualEntry.Preview) -> Review
    ) -> some View {
      if fullScreen {
        fullScreenCover(item: item, onDismiss: onDismiss, content: content)
      } else {
        sheet(item: item, onDismiss: onDismiss, content: content)
      }
    }
  }

  private struct AmountRowLayout: Layout {
    let stack: Bool
    private let spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let width =
        proposal.width
        ?? (subviews[0].sizeThatFits(.unspecified).width
          + spacing + subviews[2].sizeThatFits(.unspecified).width)
      let label = subviews[0].sizeThatFits(.unspecified)
      let stacked =
        stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > width
      let fieldWidth = stacked ? width : max(0, width - label.width - spacing)
      let field = subviews[1].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
      return CGSize(
        width: width,
        height: stacked ? label.height + spacing + field.height : max(label.height, field.height))
    }

    func placeSubviews(
      in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
      let label = subviews[0].sizeThatFits(.unspecified)
      let stacked =
        stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > bounds.width
      let fieldWidth = stacked ? bounds.width : max(0, bounds.width - label.width - spacing)
      subviews[0].place(
        at: CGPoint(x: bounds.minX, y: stacked ? bounds.minY : bounds.midY),
        anchor: stacked ? .topLeading : .leading, proposal: .unspecified)
      subviews[1].place(
        at: CGPoint(
          x: stacked ? bounds.minX : bounds.minX + label.width + spacing,
          y: stacked ? bounds.minY + label.height + spacing : bounds.midY),
        anchor: stacked ? .topLeading : .leading,
        proposal: ProposedViewSize(width: fieldWidth, height: nil))
    }
  }

  /// Formats thousands as the user types without letting SwiftUI rewrite the field
  /// and drop the next keystroke.
  private struct GroupedAmountField: UIViewRepresentable {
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
      if isFocused.wrappedValue {
        if !field.isFirstResponder { field.becomeFirstResponder() }
      } else if context.coordinator.wasFocused && field.isFirstResponder {
        field.resignFirstResponder()
      }
      context.coordinator.wasFocused = isFocused.wrappedValue
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
      var parent: GroupedAmountField
      var wasFocused = false
      init(_ parent: GroupedAmountField) { self.parent = parent }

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
        if field.text != formatted { field.text = formatted }
        if parent.text != formatted { parent.text = formatted }
        let end = field.endOfDocument
        field.selectedTextRange = field.textRange(from: end, to: end)
      }
    }
  }

#endif
