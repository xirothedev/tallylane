#if DEBUG
  import Foundation

  /// A transient test fixture, never a production ledger or a provider identity.
  enum SyntheticManualEntry {
    enum Direction: String, CaseIterable { case unresolved, inflow, outflow }
    enum Meaning: String, CaseIterable { case unresolved, expense, income, transfer, refund }
    enum Convention: String, CaseIterable { case vietnamese, english }

    struct Draft: Equatable {
      var amountText = ""
      var currency = "VND"
      var convention: Convention = .vietnamese
      var direction: Direction = .unresolved
      var meaning: Meaning = .unresolved
      var amountConfirmed = false
      var directionConfirmed = false
      var meaningConfirmed = false
      var category = ""
      var categoryConfirmed = false
      var note = ""
      var account = ""
      var source = ""
      var date = Date()
      var timeZoneID = TimeZone.current.identifier
      var hasCategory: Bool { !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

      func dateText(locale: Locale) -> String {
        let style = Date.FormatStyle(
          date: .abbreviated, time: .shortened, locale: locale,
          timeZone: TimeZone(identifier: timeZoneID) ?? .current)
        return date.formatted(style)
      }

      func parsed() throws -> TransactionInput.Draft {
        try TransactionInput.parse(
          amountText, currencyCode: currency,
          locale: convention == .vietnamese ? .vietnamese : .english)
      }

      /// Completion uses the same confirmed-field rule as preview acceptance.
      /// Accepting the preview confirms the suggested values it presents, so a
      /// known but unconfirmed direction or meaning is completable.
      /// Saving an incomplete draft does not require these fields.
      var canCompleteTransaction: Bool {
        guard let accepted = try? accepted(), let reviewed = try? accepted.reviewed(),
          let amount = reviewed.amount.confirmedValue, amount.minorUnits != 0
        else {
          return false
        }
        return reviewed.direction.confirmedValue != nil
          && reviewed.meaning.confirmedValue != nil
      }

      mutating func refreshAmount() {
        amountConfirmed = false
        directionConfirmed = false
        meaningConfirmed = false
        guard let parsed = try? parsed() else {
          direction = .unresolved
          return
        }
        switch parsed.sign {
        case .plus: direction = .inflow
        case .minus: direction = .outflow
        case .unsigned: direction = .unresolved
        }
      }

      /// Only an explicit menu choice confirms this field, including a suggested value.
      mutating func selectDirection(_ value: Direction) {
        direction = value
        directionConfirmed = value != .unresolved
      }

      mutating func selectMeaning(_ value: Meaning) {
        meaning = value
        meaningConfirmed = value != .unresolved
      }

      /// Accepting a preview confirms its concrete values, never unknowns.
      func accepted() throws -> Draft {
        _ = try parsed()
        var result = self
        result.amountConfirmed = true
        result.directionConfirmed = direction != .unresolved
        result.meaningConfirmed = meaning != .unresolved
        result.categoryConfirmed = hasCategory
        return result
      }

      func ledgerValue() throws -> LedgerValue {
        let parsed = try parsed()
        guard case .suggested(let amount) = parsed.amount else {
          throw AmountInput.ValidationError.malformed
        }
        let dir: LedgerValue.Direction
        switch direction {
        case .inflow: dir = .inflow
        case .outflow: dir = .outflow
        case .unresolved: throw AmountInput.ValidationError.malformed
        }
        let mean: LedgerValue.Meaning
        switch meaning {
        case .expense: mean = .expense
        case .income: mean = .income
        case .transfer: mean = .internalTransfer
        case .refund: mean = .refund
        case .unresolved: mean = .unknown
        }
        let trimmedCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        return LedgerValue(
          minorUnits: amount.minorUnits,
          currencyCode: amount.currencyCode,
          direction: dir,
          meaning: mean,
          amountConfirmed: amountConfirmed,
          directionConfirmed: directionConfirmed,
          meaningConfirmed: meaningConfirmed,
          category: trimmedCategory.isEmpty ? nil : trimmedCategory,
          categoryConfirmed: categoryConfirmed && !trimmedCategory.isEmpty,
          accountID: trimmedAccount.isEmpty ? nil : trimmedAccount,
          accountConfirmed: !trimmedAccount.isEmpty,
          sourceID: trimmedSource.isEmpty ? nil : trimmedSource,
          sourceConfirmed: !trimmedSource.isEmpty,
          occurredAt: date)
      }

      func reviewed() throws -> TransactionInput.Draft {
        var result = try parsed()
        if amountConfirmed, case .suggested(let value) = result.amount {
          result.amount = .confirmed(value)
        }
        switch direction {
        case .unresolved: result.direction = .unreviewed
        case .inflow:
          result.direction = directionConfirmed ? .confirmed(.inflow) : .suggested(.inflow)
        case .outflow:
          result.direction = directionConfirmed ? .confirmed(.outflow) : .suggested(.outflow)
        }
        let mapped: Spending.Meaning?
        switch meaning {
        case .unresolved: mapped = nil
        case .expense: mapped = .expense
        case .income: mapped = .income
        case .transfer: mapped = .internalTransfer
        case .refund: mapped = .refund
        }
        if let mapped {
          result.meaning = meaningConfirmed ? .confirmed(mapped) : .suggested(mapped)
        }
        if hasCategory {
          result.category = categoryConfirmed ? .confirmed(category) : .suggested(category)
        }
        return result
      }
    }

    struct Record: Identifiable {
      let id: UUID
      var draft: Draft
      var reviewed: TransactionInput.Draft
      var value: LedgerValue
      var version: Int64
      var revisions: [Revision]
      var possibleDuplicateOf: [UUID] = []
    }

    struct Revision {
      let before: LedgerValue
      let after: LedgerValue
      let beforeDraft: Draft
      let afterDraft: Draft
      let origin: String
      let time: Date
    }

    struct DraftRecord: Identifiable, Equatable {
      let id: UUID
      var draft: Draft
      var revision = UUID()
    }

    struct DraftInboxItem: Identifiable, Equatable {
      var id: UUID { draftID }
      let draftID: UUID
    }

    struct Preview: Identifiable {
      let id: UUID
      let draft: Draft
      let completingDraftID: UUID?
      let completingDraftRevision: UUID?
    }

    #if DEBUG
      /// DEBUG-only deterministic seed for UI tests. No real data. Does not bypass duplicate assessment/commit logic.
      static func makeSourceClearSeed() throws -> (MemoryStore, Draft) {
        let store = MemoryStore()
        let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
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
        candidate.timeZoneID = tz.identifier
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
        let tz = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        let date =
          calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 9, minute: 30))
          ?? Date(timeIntervalSince1970: 1_796_500_200)

        func makeDraft(note: String, category: String, account: String, source: String) throws
          -> Draft
        {
          var d = Draft()
          d.currency = "USD"
          d.convention = .english
          d.amountText = "12.34"
          d.refreshAmount()
          d.selectDirection(.inflow)
          d.selectMeaning(.income)
          d.note = note
          d.category = category
          d.account = account
          d.source = source
          d.date = date
          d.timeZoneID = tz.identifier
          // Keep the suggested amount; direction and meaning were selected above.
          // Confirm the category as reviewed when non-empty.
          if !category.isEmpty { d.categoryConfirmed = true }
          return d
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
    #endif

    /// Exists only for the lifetime of this debug screen.
    final class MemoryStore {
      #if DEBUG
        private(set) var sourceTrace: [String] = []
        private var traceEnabled: Bool {
          ProcessInfo.processInfo.arguments.contains("-debug-source-trace")
        }
        private func trace(_ s: String) { if traceEnabled { sourceTrace.append(s) } }
        func traceDraft(field: String, oldLen: Int, newLen: Int) {
          trace("draftSet \(field) oldLen=\(oldLen) newLen=\(newLen)")
        }
      #else
        private func trace(_ s: String) {}
        func traceDraft(field: String, oldLen: Int, newLen: Int) {}
      #endif
      enum PreviewError: Error, Equatable { case stale, incompleteForTransaction }
      enum DuplicateError: Error, Equatable { case stale, invalidCandidate }
      struct DuplicateMatch: Identifiable, Equatable {
        let id: UUID
        let version: Int64
        let value: LedgerValue
        let draft: Draft
        var candidate: DuplicateReview.Candidate {
          get throws { try DuplicateReview.Candidate(id: id, version: version, value: value) }
        }
      }
      struct DuplicateReviewState: Identifiable {
        let id = UUID()
        let draft: Draft
        let completingDraftID: UUID?
        let completingDraftRevision: UUID?
        let review: DuplicateReview.Review
        let matches: [DuplicateMatch]
      }
      struct OverwritePreview: Identifiable {
        let id = UUID()
        let stateID: UUID
        let completingDraftID: UUID?
        let completingDraftRevision: UUID?
        let plan: DuplicateReview.Preview
        let draft: Draft
        let beforeDraft: Draft
        let afterDraft: Draft
      }

      private(set) var records: [Record] = []
      private(set) var drafts: [DraftRecord] = []
      private var activePreview: Preview?
      private var activeDuplicateStateID: UUID?
      private var activeOverwritePreview: OverwritePreview?

      /// One actionable Work item exists while any draft exists.
      var hasDraftWorkItem: Bool { !drafts.isEmpty }
      var draftWorkItemCount: Int { drafts.count }
      var draftInboxItems: [DraftInboxItem] { drafts.map { DraftInboxItem(draftID: $0.id) } }

      func draft(id: UUID) -> DraftRecord? { drafts.first { $0.id == id } }

      @discardableResult
      func saveDraft(_ draft: Draft, id: UUID? = nil) -> DraftRecord {
        if let id, let index = drafts.firstIndex(where: { $0.id == id }) {
          drafts[index].draft = draft
          drafts[index].revision = UUID()
          return drafts[index]
        }
        let record = DraftRecord(id: id ?? UUID(), draft: draft)
        drafts.append(record)
        return record
      }

      func removeDraft(id: UUID) {
        drafts.removeAll { $0.id == id }
      }

      func makePreview(_ draft: Draft, completingDraftID: UUID? = nil) throws -> Preview {
        trace("makePreview sourceLen=\(draft.source.count) catLen=\(draft.category.count)")
        activePreview = nil
        activeDuplicateStateID = nil
        activeOverwritePreview = nil
        guard draft.canCompleteTransaction else { throw PreviewError.incompleteForTransaction }
        let revision: UUID?
        if let completingDraftID {
          guard let saved = self.draft(id: completingDraftID) else { throw PreviewError.stale }
          revision = saved.revision
        } else {
          revision = nil
        }
        _ = try draft.reviewed()
        let preview = Preview(
          id: UUID(), draft: draft, completingDraftID: completingDraftID,
          completingDraftRevision: revision)
        activePreview = preview
        return preview
      }

      func cancelPreview() { activePreview = nil }
      func cancelOverwritePreview() { activeOverwritePreview = nil }
      func cancelDuplicateReview() {
        activeDuplicateStateID = nil
        activeOverwritePreview = nil
      }

      /// Manual synthetic duplicate check. Candidates are existing in-memory completed records
      /// with the same economic interpretation (amount/currency/direction/meaning). No provider identity.
      func assessManualDuplicate(for draft: Draft, completingDraftID: UUID? = nil) throws
        -> DuplicateReviewState?
      {
        guard draft.canCompleteTransaction else { return nil }
        let revision: UUID?
        if let completingDraftID {
          guard let saved = self.draft(id: completingDraftID) else { throw DuplicateError.stale }
          revision = saved.revision
        } else {
          revision = nil
        }
        let value = try draft.accepted().ledgerValue()
        let matches = records.compactMap { record -> DuplicateMatch? in
          guard record.value.minorUnits == value.minorUnits,
            record.value.currencyCode == value.currencyCode,
            record.value.direction == value.direction,
            record.value.meaning == value.meaning
          else { return nil }
          return DuplicateMatch(
            id: record.id, version: record.version, value: record.value, draft: record.draft)
        }
        guard !matches.isEmpty else { return nil }
        let candidates = try matches.map { try $0.candidate }
        let event = DuplicateReview.Event(origin: .manual, evidence: nil, interpretation: value)
        let assessment = try DuplicateReview.assess(event, observed: [], candidates: candidates)
        guard case .review(let review) = assessment, review.destination == .manualReview else {
          return nil
        }
        let state = DuplicateReviewState(
          draft: draft, completingDraftID: completingDraftID, completingDraftRevision: revision,
          review: review, matches: matches)
        activeDuplicateStateID = state.id
        activeOverwritePreview = nil
        return state
      }

      func makeOverwritePreview(
        _ state: DuplicateReviewState, candidateID: UUID, currentDraft: Draft
      ) throws -> OverwritePreview {
        trace(
          "makeOverwritePreview sourceLen=\(currentDraft.source.count) catLen=\(currentDraft.category.count)"
        )
        activeOverwritePreview = nil
        guard activeDuplicateStateID == state.id, currentDraft == state.draft else {
          throw DuplicateError.stale
        }
        guard case .overwrite(let plan) = try state.review.plan(.overwrite(candidateID)) else {
          throw DuplicateError.invalidCandidate
        }
        // Revalidate candidate still exists at same version/value.
        guard let record = records.first(where: { $0.id == candidateID }),
          record.version == plan.expectedVersion,
          record.value == plan.before
        else { throw DuplicateError.stale }
        let beforeDraft = record.draft
        let afterDraft = try currentDraft.accepted()
        let preview = OverwritePreview(
          stateID: state.id, completingDraftID: state.completingDraftID,
          completingDraftRevision: state.completingDraftRevision,
          plan: plan, draft: currentDraft, beforeDraft: beforeDraft, afterDraft: afterDraft)
        activeOverwritePreview = preview
        return preview
      }

      @discardableResult
      func commitOverwrite(
        _ preview: OverwritePreview, currentDraft: Draft, completingDraftID: UUID? = nil
      ) throws -> Draft {
        guard let active = activeOverwritePreview, active.id == preview.id,
          active.stateID == preview.stateID,
          activeDuplicateStateID == preview.stateID,
          active.draft == preview.draft, currentDraft == active.draft,
          active.completingDraftID == completingDraftID,
          completingDraftID.map({
            self.draft(id: $0)?.revision == active.completingDraftRevision
          }) ?? true
        else {
          activeOverwritePreview = nil
          activeDuplicateStateID = nil
          throw DuplicateError.stale
        }
        guard currentDraft.canCompleteTransaction else {
          activeOverwritePreview = nil
          activeDuplicateStateID = nil
          throw PreviewError.incompleteForTransaction
        }
        let accepted = try currentDraft.accepted()
        let reviewed = try accepted.reviewed()
        let newValue = try accepted.ledgerValue()
        guard let index = records.firstIndex(where: { $0.id == preview.plan.transactionID }) else {
          activeOverwritePreview = nil
          activeDuplicateStateID = nil
          throw DuplicateError.stale
        }
        let existing = records[index]
        guard existing.version == preview.plan.expectedVersion,
          existing.value == preview.plan.before
        else {
          activeOverwritePreview = nil
          activeDuplicateStateID = nil
          throw DuplicateError.stale
        }
        let revision = Revision(
          before: existing.value, after: newValue, beforeDraft: existing.draft,
          afterDraft: accepted, origin: "manual", time: Date())
        records[index].draft = accepted
        records[index].reviewed = reviewed
        records[index].value = newValue
        records[index].version = existing.version + 1
        records[index].revisions.append(revision)
        activeOverwritePreview = nil
        activeDuplicateStateID = nil
        if let completingDraftID { removeDraft(id: completingDraftID) }
        return accepted
      }

      @discardableResult
      func addSeparately(
        _ state: DuplicateReviewState, currentDraft: Draft, completingDraftID: UUID? = nil
      ) throws -> Draft {
        guard activeDuplicateStateID == state.id, currentDraft == state.draft,
          state.completingDraftID == completingDraftID,
          completingDraftID.map({
            self.draft(id: $0)?.revision == state.completingDraftRevision
          }) ?? true
        else { throw DuplicateError.stale }
        // Revalidate candidates still exist at same versions (possible-match links must point to real in-memory records).
        for match in state.matches {
          guard let record = records.first(where: { $0.id == match.id }),
            record.version == match.version,
            record.value == match.value
          else {
            activeDuplicateStateID = nil
            throw DuplicateError.stale
          }
        }
        guard case .addSeparately(_, let linked, _) = try state.review.plan(.addSeparately) else {
          activeDuplicateStateID = nil
          throw DuplicateError.stale
        }
        let accepted = try acceptNewRecord(
          from: currentDraft, completingDraftID: completingDraftID, possibleDuplicateOf: linked)
        activeDuplicateStateID = nil
        activeOverwritePreview = nil
        return accepted
      }

      @discardableResult
      func accept(_ preview: Preview, currentDraft: Draft, completingDraftID: UUID? = nil) throws
        -> Draft
      {
        guard let active = activePreview, active.id == preview.id,
          active.draft == preview.draft, currentDraft == active.draft,
          active.completingDraftID == completingDraftID,
          completingDraftID.map({
            self.draft(id: $0)?.revision == active.completingDraftRevision
          }) ?? true
        else {
          activePreview = nil
          throw PreviewError.stale
        }
        guard active.draft.canCompleteTransaction else {
          activePreview = nil
          throw PreviewError.incompleteForTransaction
        }
        let accepted = try acceptNewRecord(
          from: active.draft, completingDraftID: completingDraftID, possibleDuplicateOf: [])
        activePreview = nil
        return accepted
      }

      @discardableResult
      private func acceptNewRecord(
        from draft: Draft, completingDraftID: UUID?, possibleDuplicateOf: [UUID]
      ) throws -> Draft {
        let accepted = try draft.accepted()
        let reviewed = try accepted.reviewed()
        guard let amount = reviewed.amount.confirmedValue, amount.minorUnits != 0,
          reviewed.direction.confirmedValue != nil,
          reviewed.meaning.confirmedValue != nil
        else {
          throw PreviewError.incompleteForTransaction
        }
        let value = try accepted.ledgerValue()
        records.append(
          Record(
            id: UUID(), draft: accepted, reviewed: reviewed, value: value, version: 1,
            revisions: [], possibleDuplicateOf: possibleDuplicateOf))
        if let completingDraftID { removeDraft(id: completingDraftID) }
        return accepted
      }
    }
  }
#endif
