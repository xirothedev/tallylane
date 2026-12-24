#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticManualEntryTests {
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
        XCTAssertEqual($0 as? SyntheticManualEntry.DuplicateError, .stale)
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
        XCTAssertEqual($0 as? SyntheticManualEntry.DuplicateError, .stale)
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

  }
#endif
