#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension ManualEntryTests {
    func testPreviewConfirmsSuggestedDirectionAndMeaningOnAcceptance() async throws {
      let store = ManualEntry.Store()
      var draft = ManualEntry.Draft()
      draft.amountText = "-120000"
      draft.refreshAmount()
      // Known but not explicitly confirmed: the preview presents these values.
      draft.meaning = .expense
      XCTAssertEqual(draft.direction, .outflow)
      XCTAssertFalse(draft.directionConfirmed)
      XCTAssertFalse(draft.meaningConfirmed)
      XCTAssertTrue(draft.canCompleteTransaction)

      let preview = try store.makePreview(draft)
      try await store.accept(preview, currentDraft: draft)
      let record = try XCTUnwrap(store.records.first)
      XCTAssertTrue(record.draft.directionConfirmed)
      XCTAssertTrue(record.draft.meaningConfirmed)
      XCTAssertEqual(record.value.minorUnits, 120_000)
      XCTAssertEqual(record.value.direction, .outflow)
      XCTAssertEqual(record.value.meaning, .expense)
    }

    func testCompletionGateMatchesPreviewAcceptanceAcrossFields() async throws {
      for direction in ManualEntry.Direction.allCases {
        for meaning in ManualEntry.Meaning.allCases {
          let store = ManualEntry.Store()
          var draft = ManualEntry.Draft()
          draft.amountText = "120000"
          draft.refreshAmount()
          draft.direction = direction
          draft.meaning = meaning
          if draft.canCompleteTransaction {
            let preview = try store.makePreview(draft)
            await assertNoThrowAsync(try await store.accept(preview, currentDraft: draft))
            XCTAssertEqual(store.records.count, 1)
          } else {
            XCTAssertThrowsError(try store.makePreview(draft)) {
              XCTAssertEqual(
                $0 as? ManualEntry.PreviewError, .incompleteForTransaction)
            }
            XCTAssertTrue(store.records.isEmpty)
          }
        }
      }
      var zero = ManualEntry.Draft()
      zero.amountText = "0"
      zero.refreshAmount()
      zero.selectDirection(.outflow)
      zero.selectMeaning(.expense)
      XCTAssertFalse(zero.canCompleteTransaction)
    }

    func testSavedDraftStaysReachableAndUniqueAcrossWorkAndInbox() async throws {
      let store = ManualEntry.Store()
      var draft = ManualEntry.Draft()
      draft.amountText = "12000"
      let first = store.saveDraft(draft)
      XCTAssertTrue(store.hasDraftWorkItem)
      XCTAssertEqual(store.draftInboxItems.map(\.draftID), [first.id])

      // Re-saving the same draft updates it instead of creating left second entry.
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

    func testCompletingADraftRemovesItsWorkAndInboxEntry() async throws {
      let store = ManualEntry.Store()
      var draft = ManualEntry.Draft()
      draft.amountText = "12000"
      draft.selectDirection(.outflow)
      draft.selectMeaning(.expense)
      let saved = store.saveDraft(draft)
      XCTAssertEqual(store.draftWorkItemCount, 1)
      let preview = try store.makePreview(draft, completingDraftID: saved.id)
      try await store.accept(preview, currentDraft: draft, completingDraftID: saved.id)
      XCTAssertFalse(store.hasDraftWorkItem)
      XCTAssertTrue(store.draftInboxItems.isEmpty)
      XCTAssertEqual(store.records.count, 1)
    }

    func testPreviewAcceptanceFailuresKeepTheirMeaning() {
      XCTAssertEqual(
        ManualEntryView.PreviewAcceptanceFailure(
          ManualEntry.PreviewError.stale), .stale)
      XCTAssertEqual(
        ManualEntryView.PreviewAcceptanceFailure(
          ManualEntry.PreviewError.incompleteForTransaction), .incomplete)
      XCTAssertEqual(
        ManualEntryView.PreviewAcceptanceFailure(AmountInput.ValidationError.overflow),
        .validation(.overflow))
      struct Unclassified: Error {}
      XCTAssertEqual(
        ManualEntryView.PreviewAcceptanceFailure(Unclassified()), .unknown)
    }
  }
#endif
