#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension ManualEntryTests {
    func testDuplicateNewEntryCannotCompleteAnUnrelatedSavedDraft() async throws {
      let store = ManualEntry.Store()
      var entry = ManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try await store.accept(initial, currentDraft: entry)

      var unrelated = ManualEntry.Draft()
      unrelated.note = "Unrelated synthetic draft"
      let saved = store.saveDraft(unrelated)
      let duplicate = try XCTUnwrap(store.assessManualDuplicate(for: entry))

      await assertThrowsErrorAsync(
        try await store.addSeparately(duplicate, currentDraft: entry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? ManualEntry.DuplicateError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, unrelated)
      XCTAssertEqual(store.records.count, 1)
    }

    func testDuplicateAddSeparatelyRejectsChangedSavedDraft() async throws {
      let store = ManualEntry.Store()
      var entry = ManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try await store.accept(initial, currentDraft: entry)

      var savedDraft = ManualEntry.Draft()
      savedDraft.note = "First synthetic note"
      let saved = store.saveDraft(savedDraft)
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: entry, completingDraftID: saved.id))
      savedDraft.note = "Newer synthetic note"
      store.saveDraft(savedDraft, id: saved.id)

      await assertThrowsErrorAsync(
        try await store.addSeparately(duplicate, currentDraft: entry, completingDraftID: saved.id)
      ) {
        XCTAssertEqual($0 as? ManualEntry.DuplicateError, .stale)
      }
      XCTAssertEqual(store.draft(id: saved.id)?.draft, savedDraft)
      XCTAssertEqual(store.records.count, 1)
    }

    func testDuplicateAddSeparatelyCompletesOnlyTheSelectedSavedDraft() async throws {
      let store = ManualEntry.Store()
      var entry = ManualEntry.Draft()
      entry.amountText = "-12000"
      entry.refreshAmount()
      entry.selectDirection(.outflow)
      entry.selectMeaning(.expense)
      let initial = try store.makePreview(entry)
      try await store.accept(initial, currentDraft: entry)
      let originalID = try XCTUnwrap(store.records.first?.id)

      let selected = store.saveDraft(ManualEntry.Draft())
      let other = store.saveDraft(ManualEntry.Draft())
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: entry, completingDraftID: selected.id))
      try await store.addSeparately(duplicate, currentDraft: entry, completingDraftID: selected.id)

      XCTAssertNil(store.draft(id: selected.id))
      XCTAssertNotNil(store.draft(id: other.id))
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records.last?.possibleDuplicateOf, [originalID])
    }

    func testAddSeparatelyStoresPossibleDuplicateLinksAndBlocksReplay() async throws {
      let store = ManualEntry.Store()
      var draft = ManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try await store.accept(preview, currentDraft: draft)
      let firstID = try XCTUnwrap(store.records.first?.id)

      let dup = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      _ = try await store.addSeparately(dup, currentDraft: draft)
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records[1].possibleDuplicateOf, [firstID])
      // One-use decision token: replay rejected.
      await assertThrowsErrorAsync(try await store.addSeparately(dup, currentDraft: draft))
      XCTAssertEqual(store.records.count, 2)
    }

    func testManualDuplicateReviewAddSeparatelyKeepsBothRecords() async throws {
      let store = ManualEntry.Store()
      var draft = ManualEntry.Draft()
      draft.amountText = "-12000"
      draft.refreshAmount()
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let preview = try store.makePreview(draft)
      try await store.accept(preview, currentDraft: draft)
      XCTAssertEqual(store.records.count, 1)

      // Identical legitimate entry: duplicate detected but user can add separately.
      let dup = try XCTUnwrap(store.assessManualDuplicate(for: draft))
      XCTAssertEqual(dup.matches.count, 1)
      let added = try await store.addSeparately(dup, currentDraft: draft)
      XCTAssertEqual(store.records.count, 2)
      XCTAssertEqual(store.records[0].value.minorUnits, 12000)
      XCTAssertEqual(store.records[1].value.minorUnits, 12000)
      XCTAssertEqual(added.direction, .outflow)
      XCTAssertTrue(store.records.allSatisfy { $0.revisions.isEmpty })
    }

    func testFormattedAmountUsesCurrencyMinorUnits() async throws {
      var draft = ManualEntry.Draft()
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
