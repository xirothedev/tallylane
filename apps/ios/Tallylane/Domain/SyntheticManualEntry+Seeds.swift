import Foundation

#if DEBUG
  extension SyntheticManualEntry {
    /// DEBUG-only deterministic seed for UI tests.
    ///
    /// No real data. Does not bypass duplicate assessment/commit logic.
    static func makeSourceClearSeed() throws -> (MemoryStore, Draft) {
      let store = MemoryStore()
      let timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = timeZone
      let date =
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 9, minute: 30))
        ?? Date(timeIntervalSince1970: 1_796_500_200)

      var candidate = Draft()
      candidate.currency = "USD"
      candidate.convention = .english
      candidate.amountText = "12.34"
      candidate.refreshAmount()
      candidate.selectDirection(.inflow)
      candidate.selectMeaning(.income)
      candidate.note = "B note"
      candidate.category = "B cat"
      candidate.account = "B acc"
      candidate.source = "B src"
      candidate.date = date
      candidate.timeZoneID = timeZone.identifier
      candidate.categoryConfirmed = true
      let preview = try store.makePreview(candidate)
      try store.accept(preview, currentDraft: candidate)

      var current = candidate
      current.note = "NEW note"
      current.category = "B cat"  // test will clear this via UI
      current.categoryConfirmed = true
      current.account = "B acc"
      current.source = "B src"  // test will clear this via UI
      return (store, current)
    }

    static func makeDuplicateOverwriteSeed() throws -> (MemoryStore, Draft) {
      let store = MemoryStore()
      let timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = timeZone
      let date =
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 9, minute: 30))
        ?? Date(timeIntervalSince1970: 1_796_500_200)

      func makeDraft(note: String, category: String, account: String, source: String) throws
        -> Draft
      {
        var draft = Draft()
        draft.currency = "USD"
        draft.convention = .english
        draft.amountText = "12.34"
        draft.refreshAmount()
        draft.selectDirection(.inflow)
        draft.selectMeaning(.income)
        draft.note = note
        draft.category = category
        draft.account = account
        draft.source = source
        draft.date = date
        draft.timeZoneID = timeZone.identifier
        // Keep the suggested amount; direction and meaning were selected above.
        // Confirm the category as reviewed when non-empty.
        if !category.isEmpty { draft.categoryConfirmed = true }
        return draft
      }

      // Record A
      let draftA = try makeDraft(
        note: "A note", category: "A cat", account: "A acc", source: "A src")
      let previewA = try store.makePreview(draftA)
      try store.accept(previewA, currentDraft: draftA)

      // Record B (same economic key, different optional fields)
      let draftB = try makeDraft(
        note: "B note", category: "B cat", account: "B acc", source: "B src")
      guard let dupB = try store.assessManualDuplicate(for: draftB) else {
        throw SeedError.expectedDuplicateReview
      }
      // Add separately to keep both records.
      try store.addSeparately(dupB, currentDraft: draftB)

      // Current draft: same economic key, changed optional values (some empty)
      var current = try makeDraft(note: "NEW note", category: "", account: "NEW acc", source: "")
      current.categoryConfirmed = false
      return (store, current)
    }

    /// A deterministic UI-test seed reached an unexpected state.
    enum SeedError: Error, Equatable { case expectedDuplicateReview }
  }
#endif
