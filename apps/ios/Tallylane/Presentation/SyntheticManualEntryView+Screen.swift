#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension SyntheticManualEntryView {
    var entryScreen: some View {
      entrySheets
        .confirmSheetDiscard(when: hasUnsavedEntry, blocked: photoLoading, onAttempt: requestClose)
    }

    var entrySheets: some View {
      entryChrome
        .entryPreview(
          item: $preview, fullScreen: horizontalSizeClass == .regular,
          onDismiss: { store.cancelPreview() },
          content: { item in
            SyntheticEntryPreview(
              draft: item.draft, durable: store.isDurable,
              isCorrection: editingRecord != nil
            ) {
              acceptPreview(item)
            }
          }
        )
        .sheet(isPresented: $editingDate) {
          dateEditorSheet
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
          duplicateReviewSheet
        }
        .sheet(item: $overwritePreview, onDismiss: dismissOverwritePreview) { preview in
          overwritePreviewSheet(preview)
        }
    }

    var entryChrome: some View {
      entryPickers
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
          handleDraftChange()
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
    }

    var entryPickers: some View {
      NavigationStack {
        entryForm
          .scrollDismissesKeyboard(.interactively)
          .safeAreaInset(edge: .bottom) {
            entryKeyboardTools
          }
          .photosPicker(isPresented: $pickingPhoto, selection: $photoSelection, matching: .images)
          .sheet(isPresented: $choosingMeaning) {
            meaningPickerSheet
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
      }
    }

    var entryForm: some View {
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
    }

    @ViewBuilder var entryKeyboardTools: some View {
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

    var meaningPickerSheet: some View {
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

    var dateEditorSheet: some View {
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

    func handleDraftChange() {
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

    func acceptPreview(_ item: SyntheticManualEntry.Preview) {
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

#endif
