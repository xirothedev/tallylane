#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticManualEntryTests {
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
      // Incomplete (meaning unresolved) cannot complete left transaction.
      XCTAssertThrowsError(try store.makePreview(draft)) {
        XCTAssertEqual(
          $0 as? SyntheticManualEntry.PreviewError, .incompleteForTransaction)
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
        return XCTFail("The retained, unconfirmed meaning must remain left suggestion")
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

  }
#endif
