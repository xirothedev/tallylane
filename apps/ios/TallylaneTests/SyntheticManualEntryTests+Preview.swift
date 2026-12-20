#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticManualEntryTests {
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
            $0 as? SyntheticManualEntry.PreviewError, .incompleteForTransaction)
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
      var left = SyntheticManualEntry.Draft()
      left.amountText = "12000"
      left.note = "raw note"
      let first = store.saveDraft(left)
      XCTAssertEqual(store.draftWorkItemCount, 1)
      XCTAssertEqual(store.draftInboxItems.map(\.draftID), [first.id])

      var right = SyntheticManualEntry.Draft()
      right.amountText = ""
      right.meaning = .expense
      right.selectMeaning(.expense)
      let second = store.saveDraft(right)
      XCTAssertEqual(store.draftWorkItemCount, 2)
      XCTAssertEqual(Set(store.draftInboxItems.map(\.draftID)), Set([first.id, second.id]))

      // Update first draft in place (same actionable inbox item id).
      left.note = "updated"
      let updated = store.saveDraft(left, id: first.id)
      XCTAssertEqual(updated.id, first.id)
      XCTAssertEqual(store.drafts.count, 2)
      XCTAssertEqual(store.draft(id: first.id)?.draft.note, "updated")

      // Drafts are not completed records and do not count as spending.
      XCTAssertTrue(store.records.isEmpty)
      XCTAssertEqual(try Spending.total([]), [:])

      // Complete one draft; other remains.
      left = try XCTUnwrap(store.draft(id: first.id)?.draft)
      left.amountText = "-12000"
      left.refreshAmount()
      left.selectDirection(.outflow)
      left.selectMeaning(.expense)
      let preview = try store.makePreview(left, completingDraftID: first.id)
      try store.accept(preview, currentDraft: left, completingDraftID: first.id)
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
        XCTAssertEqual($0 as? SyntheticManualEntry.PreviewError, .stale)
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
        XCTAssertEqual($0 as? SyntheticManualEntry.PreviewError, .stale)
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
        XCTAssertEqual($0 as? SyntheticManualEntry.PreviewError, .stale)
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
          $0 as? SyntheticManualEntry.PreviewError, .incompleteForTransaction)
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

  }
#endif
