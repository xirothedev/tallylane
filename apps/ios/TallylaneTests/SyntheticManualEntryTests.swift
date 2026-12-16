#if DEBUG
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticManualEntryTests: XCTestCase {
    func testShortcutPhotoCanBeRetriedWithoutOverwritingOrRecreatingDraft() async throws {
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      let url = root.appending(path: "ledger.sqlite")
      let fingerprint = AgentPhotoReview.fingerprint(for: Data("Synthetic receipt".utf8))
      let photo = AgentPhotoReview.Details(review: .suggestion(amount: 42_000, inflow: false))
      let id: UUID
      do {
        let store = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
        let imported = try XCTUnwrap(
          store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Transaction photo")
        )
        id = imported.id
        XCTAssertEqual(imported.draft.amountText, "42000")
        XCTAssertEqual(imported.draft.direction, .outflow)
        XCTAssertFalse(imported.draft.directionConfirmed)
        XCTAssertEqual(imported.draft.meaning, .unresolved)
        XCTAssertTrue(store.records.isEmpty)
        var edited = imported.draft
        edited.note = "My corrected note"
        _ = try store.writeDraft(edited, id: id, expectedRevision: imported.revision)
      }
      let store = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let pending = try XCTUnwrap(store.takeShortcutReview())
      XCTAssertEqual(pending.id, id)
      XCTAssertEqual(pending.draft.note, "My corrected note")
      XCTAssertNil(try store.takeShortcutReview())
      let reopened = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Transaction photo"))
      XCTAssertEqual(reopened.id, id)
      XCTAssertEqual(try store.takeShortcutReview()?.id, id)
      XCTAssertEqual(reopened.draft.note, "My corrected note")
      XCTAssertEqual(store.drafts.map(\.id), [id])
      var final = reopened.draft
      final.selectDirection(.outflow)
      final.selectMeaning(.expense)
      let preview = try store.makePreview(final, completingDraftID: id)
      try store.accept(preview, currentDraft: final, completingDraftID: id)
      XCTAssertNil(
        try store.saveShortcutPhotoDraft(
          photo, fingerprint: fingerprint, source: "Transaction photo"))
      XCTAssertTrue(store.drafts.isEmpty)
      let recorded = try XCTUnwrap(store.records.first)
      XCTAssertNotEqual(recorded.id, id)
      try store.deleteRecord(recorded)

      let reimported = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Transaction photo"))
      XCTAssertNotEqual(reimported.id, id)
      var reentered = reimported.draft
      reentered.selectDirection(.outflow)
      reentered.selectMeaning(.expense)
      let retry = try store.makePreview(reentered, completingDraftID: reimported.id)
      try store.accept(retry, currentDraft: reentered, completingDraftID: reimported.id)
      XCTAssertNotEqual(store.records.first?.id, recorded.id)
      XCTAssertEqual(store.records.count, 1)
    }

    func testPickerCannotSaveOrConfirmAnImageImportedByShortcutAfterScanning() throws {
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      let url = root.appending(path: "ledger.sqlite")
      let picker = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let shortcut = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let photo = AgentPhotoReview.Details(review: .suggestion(amount: 42_000, inflow: false))
      let fingerprint = AgentPhotoReview.fingerprint(for: Data("Same photo".utf8))
      var picked = SyntheticManualEntry.Draft()
      picked.suggestPhotoFields(photo, source: "Photo picker", includeDate: true)
      picked.retainPhotoFingerprints([fingerprint])
      picked.selectDirection(.outflow)
      picked.selectMeaning(.expense)
      let preview = try picker.makePreview(picked)
      let imported = try XCTUnwrap(
        shortcut.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Shortcut"))
      XCTAssertThrowsError(try picker.writeDraft(picked, id: nil)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .photoAlreadyCaptured)
      }
      XCTAssertThrowsError(try picker.accept(preview, currentDraft: picked)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .photoAlreadyCaptured)
      }
      try picker.refreshFromRepository()
      XCTAssertEqual(picker.drafts.map(\.id), [imported.id])
      XCTAssertTrue(picker.records.isEmpty)
    }

    func testPhotoOverwriteRetainsFingerprintsFromTheRecordAndCompletingDraft() throws {
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      let repository = try LedgerRepository(url: root.appending(path: "ledger.sqlite"))
      let store = try SyntheticManualEntry.MemoryStore(repository: repository)
      let photo = AgentPhotoReview.Details(review: .suggestion(amount: 42_000, inflow: false))
      let first = AgentPhotoReview.fingerprint(for: Data("First photo".utf8))
      let second = AgentPhotoReview.fingerprint(for: Data("Second photo".utf8))
      var picked = SyntheticManualEntry.Draft()
      picked.suggestPhotoFields(photo, source: "Transaction photo", includeDate: true)
      picked.retainPhotoFingerprints([first])
      let saved = try store.writeDraft(picked, id: nil)
      let reopened = try store.saveShortcutPhotoDraft(photo, fingerprint: first, source: "Photo")
      XCTAssertEqual(reopened?.id, saved.id)
      picked.selectDirection(.outflow)
      picked.selectMeaning(.expense)
      let preview = try store.makePreview(picked, completingDraftID: saved.id)
      try store.accept(preview, currentDraft: picked, completingDraftID: saved.id)
      let original = try XCTUnwrap(store.records.first)

      let imported = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: second, source: "Photo"))
      var replacement = imported.draft
      replacement.date = picked.date
      replacement.selectDirection(.outflow)
      replacement.selectMeaning(.expense)
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: replacement, completingDraftID: imported.id))
      let overwrite = try store.makeOverwritePreview(
        duplicate, candidateID: original.id, currentDraft: replacement)
      try store.commitOverwrite(
        overwrite, currentDraft: replacement, completingDraftID: imported.id)

      XCTAssertNil(try store.saveShortcutPhotoDraft(photo, fingerprint: first, source: "Photo"))
      XCTAssertNil(try store.saveShortcutPhotoDraft(photo, fingerprint: second, source: "Photo"))
      XCTAssertEqual(store.records.map(\.id), [original.id])
      XCTAssertTrue(store.drafts.isEmpty)
    }

    func testSignIsOnlySuggestedDirectionAndMeaningIsIndependent() async throws {
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-120000"
      draft.refreshAmount()
      XCTAssertEqual(draft.direction, .outflow)
      XCTAssertFalse(draft.directionConfirmed)
      XCTAssertEqual(draft.meaning, .unresolved)
      var reviewed = try draft.reviewed()
      XCTAssertNil(reviewed.spendingEntry())
      guard case .suggested(.outflow) = reviewed.direction else {
        return XCTFail("Direction must remain suggested")
      }
      draft = try draft.accepted()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      reviewed = try draft.reviewed()
      let entry = try XCTUnwrap(reviewed.spendingEntry())
      XCTAssertNil(entry.category)
      XCTAssertEqual(try Spending.total([entry]), ["VND": 120_000])
      draft.amountConfirmed = false
      XCTAssertNil(try draft.reviewed().spendingEntry())
      draft.amountConfirmed = true
      draft.directionConfirmed = false
      XCTAssertNil(try draft.reviewed().spendingEntry())
      draft.directionConfirmed = true
      draft.meaningConfirmed = false
      XCTAssertNil(try draft.reviewed().spendingEntry())
    }

    func testTypedErrorsFormattingAndCorrectionInvalidateConfirmations() async throws {
      var draft = SyntheticManualEntry.Draft()
      draft.currency = "USD"
      draft.convention = .english
      draft.amountText = "+1,234.56"
      draft.refreshAmount()
      XCTAssertEqual(draft.direction, .inflow)
      draft.amountConfirmed = true
      draft.selectDirection(.inflow)
      draft.selectMeaning(.income)
      draft.amountText = "-1.234"
      draft.refreshAmount()
      XCTAssertFalse(draft.amountConfirmed)
      XCTAssertFalse(draft.directionConfirmed)
      XCTAssertFalse(draft.meaningConfirmed)
      XCTAssertThrowsError(try draft.reviewed()) {
        XCTAssertEqual($0 as? AmountInput.ValidationError, .excessivePrecision)
      }
      draft.amountText = "--1"
      XCTAssertThrowsError(try draft.reviewed()) {
        XCTAssertEqual($0 as? AmountInput.ValidationError, .signNotAllowed)
      }
    }

    func testFakeOnlyWritesOnAcceptAndPreservesPartialReview() async throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-120"
      draft.refreshAmount()
      // Incomplete (meaning unresolved) cannot complete a transaction.
      XCTAssertThrowsError(try store.makePreview(draft)) {
        XCTAssertEqual(
          $0 as? SyntheticManualEntry.MemoryStore.PreviewError, .incompleteForTransaction)
      }
      XCTAssertEqual(store.records.count, 0)
      // Save as draft preserves raw inputs and reviewed selections.
      draft.selectDirection(.outflow)  // explicit choice, meaning still unresolved
      let saved = store.saveDraft(draft)
      XCTAssertEqual(store.records.count, 0)
      XCTAssertEqual(store.drafts.count, 1)
      XCTAssertEqual(store.drafts.first?.id, saved.id)
      XCTAssertEqual(store.drafts.first?.draft.amountText, "-120")
      XCTAssertTrue(store.drafts.first?.draft.directionConfirmed == true)
      XCTAssertFalse(store.drafts.first?.draft.meaningConfirmed == true)
      // Completing after selecting meaning works and removes draft.
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft, completingDraftID: saved.id)
      try store.accept(preview, currentDraft: draft, completingDraftID: saved.id)
      XCTAssertEqual(store.records.count, 1)
      XCTAssertTrue(store.drafts.isEmpty)
      XCTAssertNotNil(store.records[0].reviewed.amount.confirmedValue)
      XCTAssertTrue(store.records[0].draft.directionConfirmed)
      XCTAssertTrue(store.records[0].draft.meaningConfirmed)
    }

    func testDirectionCanBeCorrectedWithoutChangingOriginalSign() async throws {
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "+0"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      let reviewed = try draft.reviewed()
      XCTAssertEqual(reviewed.sign, .plus)
      guard case .confirmed(.outflow) = reviewed.direction else {
        return XCTFail("Correction lost")
      }
      guard case .unreviewed = reviewed.meaning else { return XCTFail("Meaning inferred") }
    }

    func testAcceptanceConfirmsShownSuggestionsAndPreservesNote() async throws {
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-120000"
      draft.category = "Synthetic category"
      draft.note = "Synthetic note"
      draft.refreshAmount()
      draft.selectMeaning(.expense)
      let preview = try draft.reviewed()
      XCTAssertNil(preview.amount.confirmedValue)
      XCTAssertNil(preview.category.confirmedValue)
      XCTAssertNil(preview.spendingEntry(), "A sign must not confirm direction")
      let store = SyntheticManualEntry.MemoryStore()
      let item = try store.makePreview(draft)
      try store.accept(item, currentDraft: draft)
      let record = try XCTUnwrap(store.records.first)
      XCTAssertEqual(record.draft.note, "Synthetic note")
      XCTAssertEqual(record.reviewed.category.confirmedValue, "Synthetic category")
      XCTAssertTrue(record.draft.directionConfirmed)
      XCTAssertEqual(
        try Spending.total([XCTUnwrap(record.reviewed.spendingEntry())]), ["VND": 120_000])
      draft.selectDirection(.outflow)
      let next = try store.makePreview(draft)
      try store.accept(next, currentDraft: draft)
      XCTAssertEqual(
        try Spending.total([XCTUnwrap(store.records.last?.reviewed.spendingEntry())]),
        ["VND": 120_000])
    }

    func testChoosingSuggestionAndChangingAmountRequiresNewFieldChoices() async throws {
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-10"
      draft.refreshAmount()
      XCTAssertEqual(draft.direction, .outflow)
      XCTAssertFalse(draft.directionConfirmed)
      draft.selectDirection(.outflow)  // Explicitly choosing the same suggested value counts.
      draft.selectMeaning(.expense)
      XCTAssertTrue(draft.directionConfirmed)
      XCTAssertTrue(draft.meaningConfirmed)
      draft.amountText = "-20"
      draft.refreshAmount()
      XCTAssertEqual(draft.direction, .outflow)
      XCTAssertEqual(draft.meaning, .expense)
      XCTAssertFalse(draft.directionConfirmed)
      XCTAssertFalse(draft.meaningConfirmed)
      draft.selectDirection(.outflow)
      XCTAssertFalse(draft.meaningConfirmed)
      guard case .suggested(.expense) = try draft.reviewed().meaning else {
        return XCTFail("The retained, unconfirmed meaning must remain a suggestion")
      }
      let store = SyntheticManualEntry.MemoryStore()
      let item = try store.makePreview(draft)
      try store.accept(item, currentDraft: draft)
      XCTAssertNotNil(try XCTUnwrap(store.records.first).reviewed.spendingEntry())
    }

    func testDateAndTimeZoneSurvivePreviewAndAcceptance() async throws {
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "12"
      draft.date = Date(timeIntervalSince1970: 1_700_000_000)
      draft.timeZoneID = "America/New_York"
      draft.selectDirection(.inflow)
      draft.selectMeaning(.income)
      let preview = try draft.reviewed()
      XCTAssertNil(preview.amount.confirmedValue)
      let store = SyntheticManualEntry.MemoryStore()
      let item = try store.makePreview(draft)
      try store.accept(item, currentDraft: draft)
      XCTAssertEqual(store.records.first?.draft.date, draft.date)
      XCTAssertEqual(store.records.first?.draft.timeZoneID, "America/New_York")
      let newYork = draft.dateText(locale: Locale(identifier: "en_US"))
      draft.timeZoneID = "UTC"
      XCTAssertNotEqual(newYork, draft.dateText(locale: Locale(identifier: "en_US")))
    }

    func testPreviewConsentIsOneUseAndRejectsEveryChangedField() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var original = SyntheticManualEntry.Draft()
      original.amountText = "-12"
      original.refreshAmount()
      original.selectDirection(.outflow)
      original.selectMeaning(.expense)
      let cancelled = try store.makePreview(original)
      store.cancelPreview()
      XCTAssertThrowsError(try store.accept(cancelled, currentDraft: original))
      XCTAssertTrue(store.records.isEmpty)

      let edits: [(inout SyntheticManualEntry.Draft) -> Void] = [
        { $0.amountText = "-13" }, { $0.currency = "USD" }, { $0.convention = .english },
        { $0.direction = .inflow }, { $0.meaning = .transfer }, { $0.category = "Food" },
        { $0.note = "Changed" }, { $0.account = "Changed" }, { $0.source = "Changed" },
        { $0.date = $0.date.addingTimeInterval(60) }, { $0.timeZoneID = "UTC" },
        { $0.directionConfirmed.toggle() },
      ]
      for edit in edits {
        let item = try store.makePreview(original)
        var changed = original
        edit(&changed)
        if changed == original { changed.timeZoneID = "Asia/Ho_Chi_Minh" }
        XCTAssertThrowsError(try store.accept(item, currentDraft: changed))
        XCTAssertTrue(store.records.isEmpty)
      }
      let old = try store.makePreview(original)
      let fresh = try store.makePreview(original)
      XCTAssertThrowsError(try store.accept(old, currentDraft: original))
      XCTAssertThrowsError(try store.accept(fresh, currentDraft: original))
      let accepted = try store.makePreview(original)
      try store.accept(accepted, currentDraft: original)
      XCTAssertThrowsError(try store.accept(accepted, currentDraft: original))
      XCTAssertEqual(store.records.count, 1)
      XCTAssertTrue(store.records[0].draft.directionConfirmed)
      XCTAssertTrue(store.records[0].draft.meaningConfirmed)
    }

    func testUnknownAndBlankRemainUnconfirmedAcrossCurrencies() throws {
      for currency in ["VND", "USD"] {
        var draft = SyntheticManualEntry.Draft()
        draft.currency = currency
        draft.amountText = "+12"
        draft.category = "  \n"
        draft.refreshAmount()
        // Meaning is unresolved: cannot complete, but can save draft.
        XCTAssertFalse(draft.canCompleteTransaction)
        let store = SyntheticManualEntry.MemoryStore()
        XCTAssertThrowsError(try store.makePreview(draft)) {
          XCTAssertEqual(
            $0 as? SyntheticManualEntry.MemoryStore.PreviewError, .incompleteForTransaction)
        }
        let saved = store.saveDraft(draft)
        XCTAssertTrue(store.records.isEmpty)
        XCTAssertEqual(store.drafts.count, 1)
        let record = try XCTUnwrap(store.drafts.first)
        XCTAssertEqual(record.id, saved.id)
        XCTAssertFalse(record.draft.directionConfirmed)
        XCTAssertFalse(record.draft.meaningConfirmed)
        XCTAssertFalse(record.draft.categoryConfirmed)
        // Completing requires meaning.
        draft.selectMeaning(.income)
        XCTAssertTrue(draft.canCompleteTransaction)
        let item = try store.makePreview(draft, completingDraftID: saved.id)
        try store.accept(item, currentDraft: draft, completingDraftID: saved.id)
        let completed = try XCTUnwrap(store.records.first)
        XCTAssertTrue(completed.draft.amountConfirmed)
        XCTAssertTrue(completed.draft.directionConfirmed)
        XCTAssertTrue(completed.draft.meaningConfirmed)
        XCTAssertFalse(completed.draft.categoryConfirmed)
        XCTAssertNil(completed.reviewed.category.confirmedValue)
        XCTAssertTrue(store.drafts.isEmpty)
      }
    }

    func testIncompleteDraftSaveAndMultiDraftLifecycle() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var a = SyntheticManualEntry.Draft()
      a.amountText = "12000"
      a.note = "raw note"
      let first = store.saveDraft(a)
      XCTAssertEqual(store.draftWorkItemCount, 1)
      XCTAssertEqual(store.draftInboxItems.map(\.draftID), [first.id])

      var b = SyntheticManualEntry.Draft()
      b.amountText = ""
      b.meaning = .expense
      b.selectMeaning(.expense)
      let second = store.saveDraft(b)
      XCTAssertEqual(store.draftWorkItemCount, 2)
      XCTAssertEqual(Set(store.draftInboxItems.map(\.draftID)), Set([first.id, second.id]))

      // Update first draft in place (same actionable inbox item id).
      a.note = "updated"
      let updated = store.saveDraft(a, id: first.id)
      XCTAssertEqual(updated.id, first.id)
      XCTAssertEqual(store.drafts.count, 2)
      XCTAssertEqual(store.draft(id: first.id)?.draft.note, "updated")

      // Drafts are not completed records and do not count as spending.
      XCTAssertTrue(store.records.isEmpty)
      XCTAssertEqual(try Spending.total([]), [:])

      // Complete one draft; other remains.
      a = try XCTUnwrap(store.draft(id: first.id)?.draft)
      a.amountText = "-12000"
      a.refreshAmount()
      a.selectDirection(.outflow)
      a.selectMeaning(.expense)
      let preview = try store.makePreview(a, completingDraftID: first.id)
      try store.accept(preview, currentDraft: a, completingDraftID: first.id)
      XCTAssertEqual(store.records.count, 1)
      XCTAssertEqual(store.drafts.map(\.id), [second.id])
      XCTAssertEqual(store.draftWorkItemCount, 1)
      XCTAssertEqual(
        try Spending.total([XCTUnwrap(store.records.first?.reviewed.spendingEntry())]),
        ["VND": 12_000])
    }

    func testNewEntryCannotCompleteAnUnrelatedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var savedDraft = SyntheticManualEntry.Draft()
      savedDraft.note = "Unrelated synthetic draft"
      let saved = store.saveDraft(savedDraft)

      var newEntry = SyntheticManualEntry.Draft()
      newEntry.amountText = "-12000"
      newEntry.refreshAmount()
      newEntry.selectDirection(.outflow)
      newEntry.selectMeaning(.expense)
      let preview = try store.makePreview(newEntry)

      XCTAssertThrowsError(
        try store.accept(preview, currentDraft: newEntry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.PreviewError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, savedDraft)
      XCTAssertTrue(store.records.isEmpty)
    }

    func testChangedSavedDraftCannotBeRemovedByAnEarlierPreview() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var savedDraft = SyntheticManualEntry.Draft()
      savedDraft.note = "First synthetic note"
      let saved = store.saveDraft(savedDraft)

      var editing = savedDraft
      editing.amountText = "-12000"
      editing.refreshAmount()
      editing.selectDirection(.outflow)
      editing.selectMeaning(.expense)
      let preview = try store.makePreview(editing, completingDraftID: saved.id)

      savedDraft.note = "Newer synthetic note"
      store.saveDraft(savedDraft, id: saved.id)
      XCTAssertThrowsError(
        try store.accept(preview, currentDraft: editing, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.PreviewError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, savedDraft)
      XCTAssertTrue(store.records.isEmpty)
    }

    func testRecreatedSavedDraftCannotBeRemovedByEarlierPreview() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var savedDraft = SyntheticManualEntry.Draft()
      savedDraft.note = "Synthetic draft"
      let saved = store.saveDraft(savedDraft)
      var editing = savedDraft
      editing.amountText = "-12000"
      editing.refreshAmount()
      editing.selectDirection(.outflow)
      editing.selectMeaning(.expense)
      let preview = try store.makePreview(editing, completingDraftID: saved.id)

      store.removeDraft(id: saved.id)
      store.saveDraft(savedDraft, id: saved.id)
      XCTAssertThrowsError(
        try store.accept(preview, currentDraft: editing, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.PreviewError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, savedDraft)
      XCTAssertTrue(store.records.isEmpty)
    }

    func testZeroAmountCannotCompleteButDraftCanBeSaved() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "0"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      XCTAssertFalse(draft.canCompleteTransaction)
      XCTAssertThrowsError(try store.makePreview(draft)) {
        XCTAssertEqual(
          $0 as? SyntheticManualEntry.MemoryStore.PreviewError, .incompleteForTransaction)
      }
      let saved = store.saveDraft(draft)
      XCTAssertEqual(saved.draft.amountText, "0")
      XCTAssertTrue(store.records.isEmpty)
      XCTAssertEqual(store.drafts.count, 1)
    }

    func testSignOnlyDoesNotCompleteOrCreateRecord() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-"
      // malformed amount cannot be completed; draft can still be saved (raw input preserved).
      XCTAssertFalse(draft.canCompleteTransaction)
      let saved = store.saveDraft(draft)
      XCTAssertEqual(saved.draft.amountText, "-")
      XCTAssertTrue(store.records.isEmpty)
      XCTAssertThrowsError(try store.makePreview(draft))
    }

    func testDuplicateNewEntryCannotCompleteAnUnrelatedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var entry = SyntheticManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try store.accept(initial, currentDraft: entry)

      var unrelated = SyntheticManualEntry.Draft()
      unrelated.note = "Unrelated synthetic draft"
      let saved = store.saveDraft(unrelated)
      let duplicate = try XCTUnwrap(store.assessManualDuplicate(for: entry))

      XCTAssertThrowsError(
        try store.addSeparately(duplicate, currentDraft: entry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.DuplicateError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, unrelated)
      XCTAssertEqual(store.records.count, 1)
    }

    func testDuplicateAddSeparatelyRejectsChangedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var entry = SyntheticManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try store.accept(initial, currentDraft: entry)

      var savedDraft = SyntheticManualEntry.Draft()
      savedDraft.note = "First synthetic note"
      let saved = store.saveDraft(savedDraft)
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: entry, completingDraftID: saved.id))
      savedDraft.note = "Newer synthetic note"
      store.saveDraft(savedDraft, id: saved.id)

      XCTAssertThrowsError(
        try store.addSeparately(duplicate, currentDraft: entry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.DuplicateError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, savedDraft)
      XCTAssertEqual(store.records.count, 1)
    }

    func testDuplicateAddSeparatelyCompletesOnlyTheSelectedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var entry = SyntheticManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try store.accept(initial, currentDraft: entry)
      let originalID = try XCTUnwrap(store.records.first?.id)

      let selected = store.saveDraft(SyntheticManualEntry.Draft())
      let other = store.saveDraft(SyntheticManualEntry.Draft())
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: entry, completingDraftID: selected.id))
      try store.addSeparately(duplicate, currentDraft: entry, completingDraftID: selected.id)

      XCTAssertNil(store.draft(id: selected.id))
      XCTAssertNotNil(store.draft(id: other.id))
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records.last?.possibleDuplicateOf, [originalID])
    }

    func testAddSeparatelyStoresPossibleDuplicateLinksAndBlocksReplay() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      let firstID = try XCTUnwrap(store.records.first?.id)

      let dup = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      _ = try store.addSeparately(dup, currentDraft: draft)
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records[1].possibleDuplicateOf, [firstID])
      // One-use decision token: replay rejected.
      XCTAssertThrowsError(try store.addSeparately(dup, currentDraft: draft))
      XCTAssertEqual(store.records.count, 2)
    }

    func testManualDuplicateReviewAddSeparatelyKeepsBothRecords() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      XCTAssertEqual(store.records.count, 1)

      // Identical legitimate entry: duplicate detected but user can add separately.
      let dup = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      XCTAssertEqual(dup.matches.count, 1)
      let added = try store.addSeparately(dup, currentDraft: draft)
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records[0].value.minorUnits, 12000)
      XCTAssertEqual(store.records[1].value.minorUnits, 12000)
      XCTAssertEqual(added.direction, .outflow)
      XCTAssertTrue(store.records.allSatisfy { $0.revisions.isEmpty })
    }

    func testFormattedAmountUsesCurrencyMinorUnits() throws {
      var draft = SyntheticManualEntry.Draft()
      draft.currency = "USD"
      draft.amountText = "12.34"
      draft.convention = .english
      draft.refreshAmount()
      draft.selectDirection(.inflow)
      draft.selectMeaning(.income)
      let value = try draft.accepted().ledgerValue()
      XCTAssertEqual(value.minorUnits, 1234)
      XCTAssertEqual(value.currencyCode, "USD")
    }

    func testDuplicateOverwriteCannotCompleteAnUnrelatedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var entry = SyntheticManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try store.accept(initial, currentDraft: entry)
      let original = try XCTUnwrap(store.records.first)

      var unrelated = SyntheticManualEntry.Draft()
      unrelated.note = "Unrelated synthetic draft"
      let saved = store.saveDraft(unrelated)
      entry.note = "New synthetic note"
      let duplicate = try XCTUnwrap(store.assessManualDuplicate(for: entry))
      let overwrite = try store.makeOverwritePreview(
        duplicate, candidateID: original.id, currentDraft: entry)

      XCTAssertThrowsError(
        try store.commitOverwrite(overwrite, currentDraft: entry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.DuplicateError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, unrelated)
      XCTAssertEqual(store.records.first?.version, original.version)
      XCTAssertEqual(store.records.first?.draft, original.draft)
      XCTAssertTrue(try XCTUnwrap(store.records.first).revisions.isEmpty)
    }

    func testDuplicateOverwriteRejectsChangedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var entry = SyntheticManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try store.accept(initial, currentDraft: entry)
      let original = try XCTUnwrap(store.records.first)

      var savedDraft = SyntheticManualEntry.Draft()
      savedDraft.note = "First synthetic note"
      let saved = store.saveDraft(savedDraft)
      entry.note = "Proposed synthetic note"
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: entry, completingDraftID: saved.id))
      let overwrite = try store.makeOverwritePreview(
        duplicate, candidateID: original.id, currentDraft: entry)
      savedDraft.note = "Newer synthetic note"
      store.saveDraft(savedDraft, id: saved.id)

      XCTAssertThrowsError(
        try store.commitOverwrite(overwrite, currentDraft: entry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.DuplicateError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, savedDraft)
      XCTAssertEqual(store.records.first?.version, original.version)
      XCTAssertEqual(store.records.first?.draft, original.draft)
    }

    func testDuplicateOverwriteCompletesOnlyTheSelectedSavedDraft() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var entry = SyntheticManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try store.accept(initial, currentDraft: entry)
      let original = try XCTUnwrap(store.records.first)

      let selected = store.saveDraft(SyntheticManualEntry.Draft())
      let other = store.saveDraft(SyntheticManualEntry.Draft())
      entry.note = "Updated synthetic note"
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: entry, completingDraftID: selected.id))
      let overwrite = try store.makeOverwritePreview(
        duplicate, candidateID: original.id, currentDraft: entry)
      try store.commitOverwrite(overwrite, currentDraft: entry, completingDraftID: selected.id)

      XCTAssertNil(store.draft(id: selected.id))
      XCTAssertNotNil(store.draft(id: other.id))
      XCTAssertEqual(store.records.count, 1)
      XCTAssertEqual(store.records.first?.version, original.version + 1)
      XCTAssertEqual(store.records.first?.draft.note, "Updated synthetic note")
      XCTAssertEqual(store.records.first?.revisions.count, 1)
    }

    func testManualDuplicateOverwriteKeepsRevisionHistory() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      let originalID = try XCTUnwrap(store.records.first?.id)

      var changed = draft
      changed.amountText = "-15000"
      changed.refreshAmount()
      changed.selectDirection(.outflow)
      changed.selectMeaning(.expense)
      // Not a duplicate candidate by amount heuristic (different amount), so no dialog.
      XCTAssertNil(try store.assessManualDuplicate(for: changed))

      // Force an overwrite scenario: same economic key, different note/category should still be candidate? No - heuristic uses amount/currency/direction/meaning.
      // Use same economic key but different category to verify overwrite history.
      var sameKey = draft
      sameKey.category = "Food"
      sameKey.selectMeaning(.expense)
      let dup = try XCTUnwrap(store.assessManualDuplicate(for: sameKey))
      let overwrite = try store.makeOverwritePreview(
        dup, candidateID: originalID, currentDraft: sameKey)
      XCTAssertEqual(overwrite.plan.before.minorUnits, 12000)
      XCTAssertEqual(overwrite.plan.after.minorUnits, 12000)
      try store.commitOverwrite(overwrite, currentDraft: sameKey, completingDraftID: nil)
      XCTAssertEqual(store.records.count, 1)
      XCTAssertEqual(store.records[0].id, originalID)
      XCTAssertEqual(store.records[0].version, 2)
      XCTAssertEqual(store.records[0].revisions.count, 1)
      XCTAssertEqual(store.records[0].revisions[0].before.minorUnits, 12000)
      XCTAssertEqual(store.records[0].revisions[0].after.minorUnits, 12000)
      XCTAssertEqual(store.records[0].draft.category, "Food")
    }

    func testDuplicateCancelPreservesDraftAndNoMutation() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)

      let dup = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      store.cancelDuplicateReview()
      // The cancelled decision token is unusable and nothing was written.
      XCTAssertThrowsError(try store.addSeparately(dup, currentDraft: draft)) {
        XCTAssertEqual($0 as? SyntheticManualEntry.MemoryStore.DuplicateError, .stale)
      }
      XCTAssertEqual(store.records.count, 1)
      XCTAssertEqual(store.records[0].version, 1)
      XCTAssertTrue(store.records[0].revisions.isEmpty)
      // Draft can still be saved.
      let saved = store.saveDraft(draft)
      XCTAssertEqual(saved.draft.amountText, "-12000")
    }

    func testMultipleCandidatesRequireExplicitSelection() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let p1 = try store.makePreview(draft)
      try store.accept(p1, currentDraft: draft)
      // Add separately to create a second identical legitimate record.
      let dup1 = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      try store.addSeparately(dup1, currentDraft: draft)
      XCTAssertEqual(store.records.count, 2)

      let dup2 = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      XCTAssertEqual(dup2.matches.count, 2)
      // Wrong/stale candidate id rejected.
      XCTAssertThrowsError(
        try store.makeOverwritePreview(dup2, candidateID: UUID(), currentDraft: draft))
      // Explicit selection works.
      let target = dup2.matches[1].id
      let overwrite = try store.makeOverwritePreview(dup2, candidateID: target, currentDraft: draft)
      try store.commitOverwrite(overwrite, currentDraft: draft)
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records.first(where: { $0.id == target })?.version, 2)
      XCTAssertEqual(store.records.first(where: { $0.id != target })?.version, 1)
    }

    func testStaleDraftOrRepeatedOverwriteCommitIsRejected() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      let recordID = try XCTUnwrap(store.records.first?.id)

      var changed = draft
      changed.note = "new"
      let dup = try XCTUnwrap(store.assessManualDuplicate(for: changed))
      let overwrite = try store.makeOverwritePreview(
        dup, candidateID: recordID, currentDraft: changed)
      try store.commitOverwrite(overwrite, currentDraft: changed)
      XCTAssertEqual(store.records[0].version, 2)
      // Repeated commit rejected (one-use).
      XCTAssertThrowsError(try store.commitOverwrite(overwrite, currentDraft: changed))
      XCTAssertEqual(store.records[0].version, 2)

      // Stale draft rejected.
      let dup2 = try XCTUnwrap(store.assessManualDuplicate(for: changed))
      XCTAssertThrowsError(try store.addSeparately(dup2, currentDraft: draft))
    }

    func testStaleOverwritePreviewIsRejected() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      let recordID = try XCTUnwrap(store.records.first?.id)

      var changed = draft
      changed.note = "new"
      let dup = try XCTUnwrap(store.assessManualDuplicate(for: changed))
      let overwrite = try store.makeOverwritePreview(
        dup, candidateID: recordID, currentDraft: changed)

      // Mutate record first (real overwrite) so previous overwrite preview becomes stale.
      var other = draft
      other.note = "other"
      let dup2 = try XCTUnwrap(store.assessManualDuplicate(for: other))
      let overwrite2 = try store.makeOverwritePreview(
        dup2, candidateID: recordID, currentDraft: other)
      try store.commitOverwrite(overwrite2, currentDraft: other)
      XCTAssertEqual(store.records[0].version, 2)

      XCTAssertThrowsError(try store.commitOverwrite(overwrite, currentDraft: changed))
      XCTAssertEqual(store.records[0].version, 2)
      XCTAssertEqual(store.records[0].draft.note, "other")
      XCTAssertEqual(store.records[0].revisions.count, 1)
    }

    func testPreviewConfirmsSuggestedDirectionAndMeaningOnAcceptance() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "-120000"
      draft.refreshAmount()
      // Known but not explicitly confirmed: the preview presents these values.
      draft.meaning = .expense
      XCTAssertEqual(draft.direction, .outflow)
      XCTAssertFalse(draft.directionConfirmed)
      XCTAssertFalse(draft.meaningConfirmed)
      XCTAssertTrue(draft.canCompleteTransaction)

      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      let record = try XCTUnwrap(store.records.first)
      XCTAssertTrue(record.draft.directionConfirmed)
      XCTAssertTrue(record.draft.meaningConfirmed)
      XCTAssertEqual(record.value.minorUnits, 120_000)
      XCTAssertEqual(record.value.direction, .outflow)
      XCTAssertEqual(record.value.meaning, .expense)
    }

    func testCompletionGateMatchesPreviewAcceptanceAcrossFields() throws {
      for direction in SyntheticManualEntry.Direction.allCases {
        for meaning in SyntheticManualEntry.Meaning.allCases {
          let store = SyntheticManualEntry.MemoryStore()
          var draft = SyntheticManualEntry.Draft()
          draft.amountText = "120000"
          draft.refreshAmount()
          draft.direction = direction
          draft.meaning = meaning
          if draft.canCompleteTransaction {
            let preview = try store.makePreview(draft)
            XCTAssertNoThrow(try store.accept(preview, currentDraft: draft))
            XCTAssertEqual(store.records.count, 1)
          } else {
            XCTAssertThrowsError(try store.makePreview(draft)) {
              XCTAssertEqual(
                $0 as? SyntheticManualEntry.MemoryStore.PreviewError, .incompleteForTransaction)
            }
            XCTAssertTrue(store.records.isEmpty)
          }
        }
      }
      var zero = SyntheticManualEntry.Draft()
      zero.amountText = "0"
      zero.refreshAmount()
      zero.selectDirection(.outflow)
      zero.selectMeaning(.expense)
      XCTAssertFalse(zero.canCompleteTransaction)
    }

    func testSavedDraftStaysReachableAndUniqueAcrossWorkAndInbox() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "12000"
      let first = store.saveDraft(draft)
      XCTAssertTrue(store.hasDraftWorkItem)
      XCTAssertEqual(store.draftInboxItems.map(\.draftID), [first.id])

      // Re-saving the same draft updates it instead of creating a second entry.
      draft.note = "edited"
      let updated = store.saveDraft(draft, id: first.id)
      XCTAssertEqual(updated.id, first.id)
      XCTAssertEqual(store.drafts.count, 1)
      XCTAssertEqual(store.draftInboxItems.count, 1)
      XCTAssertEqual(store.draft(id: first.id)?.draft.note, "edited")

      // Reopening by identity preserves the saved state.
      let reopened = try XCTUnwrap(store.draft(id: first.id))
      XCTAssertEqual(reopened.draft.amountText, "12000")
      XCTAssertEqual(reopened.draft.note, "edited")

      store.removeDraft(id: first.id)
      XCTAssertFalse(store.hasDraftWorkItem)
      XCTAssertTrue(store.draftInboxItems.isEmpty)
      XCTAssertNil(store.draft(id: first.id))
    }

    func testCompletingADraftRemovesItsWorkAndInboxEntry() throws {
      let store = SyntheticManualEntry.MemoryStore()
      var draft = SyntheticManualEntry.Draft()
      draft.amountText = "12000"
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let saved = store.saveDraft(draft)
      XCTAssertEqual(store.draftWorkItemCount, 1)
      let preview = try store.makePreview(draft, completingDraftID: saved.id)
      try store.accept(preview, currentDraft: draft, completingDraftID: saved.id)
      XCTAssertFalse(store.hasDraftWorkItem)
      XCTAssertTrue(store.draftInboxItems.isEmpty)
      XCTAssertEqual(store.records.count, 1)
    }

    func testPreviewAcceptanceFailuresKeepTheirMeaning() {
      XCTAssertEqual(
        SyntheticManualEntryView.PreviewAcceptanceFailure(
          SyntheticManualEntry.MemoryStore.PreviewError.stale), .stale)
      XCTAssertEqual(
        SyntheticManualEntryView.PreviewAcceptanceFailure(
          SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction), .incomplete)
      XCTAssertEqual(
        SyntheticManualEntryView.PreviewAcceptanceFailure(AmountInput.ValidationError.overflow),
        .validation(.overflow))
      struct Unclassified: Error {}
      XCTAssertEqual(
        SyntheticManualEntryView.PreviewAcceptanceFailure(Unclassified()), .unknown)
    }
  }
#endif
