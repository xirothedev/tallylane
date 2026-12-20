#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticManualEntryTests {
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
        XCTAssertEqual($0 as? SyntheticManualEntry.DuplicateError, .stale)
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
        XCTAssertEqual($0 as? SyntheticManualEntry.DuplicateError, .stale)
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
      // Not left duplicate candidate by amount heuristic (different amount), so no dialog.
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
        XCTAssertEqual($0 as? SyntheticManualEntry.DuplicateError, .stale)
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
      let firstPoint = try store.makePreview(draft)
      try store.accept(firstPoint, currentDraft: draft)
      // Add separately to create left second identical legitimate record.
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

  }
#endif
