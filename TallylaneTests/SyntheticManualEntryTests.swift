#if DEBUG
  import XCTest
  @testable import Tallylane

  @MainActor
  final class SyntheticManualEntryTests: XCTestCase {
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
      _ = try store.makePreview(draft)  // preview and cancel do not write
      XCTAssertEqual(store.records.count, 0)
      store.cancelPreview()
      let preview = try store.makePreview(draft)
      try store.accept(preview, currentDraft: draft)
      XCTAssertEqual(store.records.count, 1)
      XCTAssertNotNil(store.records[0].reviewed.amount.confirmedValue)
      XCTAssertTrue(store.records[0].draft.directionConfirmed)
      XCTAssertFalse(store.records[0].draft.meaningConfirmed)
      XCTAssertNil(store.records[0].reviewed.spendingEntry())
      draft.amountText = "broken"
      XCTAssertThrowsError(try store.makePreview(draft))
      XCTAssertEqual(store.records.count, 1)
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
      let cancelled = try store.makePreview(original)
      store.cancelPreview()
      XCTAssertThrowsError(try store.accept(cancelled, currentDraft: original))
      XCTAssertTrue(store.records.isEmpty)

      let edits: [(inout SyntheticManualEntry.Draft) -> Void] = [
        { $0.amountText = "-13" }, { $0.currency = "USD" }, { $0.convention = .english },
        { $0.direction = .inflow }, { $0.meaning = .expense }, { $0.category = "Food" },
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
      XCTAssertFalse(store.records[0].draft.meaningConfirmed)
    }

    func testUnknownAndBlankRemainUnconfirmedAcrossCurrencies() throws {
      for currency in ["VND", "USD"] {
        var draft = SyntheticManualEntry.Draft()
        draft.currency = currency
        draft.amountText = "+12"
        draft.category = "  \n"
        draft.refreshAmount()
        let store = SyntheticManualEntry.MemoryStore()
        let item = try store.makePreview(draft)
        XCTAssertFalse(draft.directionConfirmed)
        try store.accept(item, currentDraft: draft)
        let record = try XCTUnwrap(store.records.first)
        XCTAssertTrue(record.draft.amountConfirmed)
        XCTAssertTrue(record.draft.directionConfirmed)
        XCTAssertFalse(record.draft.meaningConfirmed)
        XCTAssertFalse(record.draft.categoryConfirmed)
        XCTAssertNil(record.reviewed.category.confirmedValue)
        XCTAssertNil(record.reviewed.spendingEntry())
      }
    }
  }
#endif
