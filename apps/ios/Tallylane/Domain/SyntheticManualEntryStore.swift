import Foundation

#if DEBUG
  extension SyntheticManualEntry {
    /// Keeps editor state in memory and can commit entries through the synthetic ledger.
    final class MemoryStore {
      #if DEBUG
        private(set) var sourceTrace: [String] = []
        var traceEnabled: Bool {
          ProcessInfo.processInfo.arguments.contains("-debug-source-trace")
        }
        func trace(_ message: String) {
          if traceEnabled { sourceTrace.append(message) }
        }
        func traceDraft(field: String, oldLen: Int, newLen: Int) {
          trace("draftSet \(field) oldLen=\(oldLen) newLen=\(newLen)")
        }
      #else
        func trace(_ message: String) {}
        func traceDraft(field: String, oldLen: Int, newLen: Int) {}
      #endif

      var records: [Record] = []
      var drafts: [DraftRecord] = []
      let repository: LedgerRepository?
      let unavailable: Bool
      var isDurable: Bool { repository != nil }
      var activePreview: Preview?
      var activeDuplicateStateID: UUID?
      var activeOverwritePreview: OverwritePreview?

      init(unavailable: Bool = false) {
        repository = nil
        self.unavailable = unavailable
      }

      init(repository: LedgerRepository) throws {
        let snapshot = try repository.editorSnapshot()
        self.repository = repository
        drafts = snapshot.drafts
        records = snapshot.records
        unavailable = false
      }

      static func forPrototype() -> MemoryStore {
        let arguments = ProcessInfo.processInfo.arguments
        guard ShortcutPhotoPilot.isEnabled else { return MemoryStore() }
        let flag = arguments.firstIndex(of: ShortcutPhotoPilot.durableLedgerArgument)
        let namespace = flag.flatMap { index in
          arguments.dropFirst(index + 1).first.flatMap(UUID.init(uuidString:))?.uuidString
        }
        do {
          let base = try LedgerStorage.applicationSupportRoot()
          let directory = base.appending(path: "SyntheticEditor", directoryHint: .isDirectory)
            .appending(path: namespace ?? "Demo", directoryHint: .isDirectory)
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          #if targetEnvironment(simulator)
            let repository = try LedgerRepository(url: directory.appending(path: "ledger.sqlite"))
          #else
            let repository = try LedgerStorage.openSynthetic(in: directory)
          #endif
          return try MemoryStore(repository: repository)
        } catch {
          return MemoryStore(unavailable: true)
        }
      }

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

      func writeDraft(_ draft: Draft, id: UUID?, expectedRevision: UUID? = nil) throws
        -> DraftRecord
      {
        guard !unavailable else { throw LedgerRepository.RepositoryError.storageFailure }
        let old = id.flatMap { self.draft(id: $0) }
        if id != nil, old?.revision != expectedRevision || old == nil { throw PreviewError.stale }
        let record = DraftRecord(
          id: old?.id ?? UUID(), draft: draft, shortcutReviewRequested: old?.shortcutReviewRequested
        )
        try repository?.saveEditorDraft(record, replacing: old?.revision)
        if let index = drafts.firstIndex(where: { $0.id == record.id }) {
          drafts[index] = record
        } else {
          drafts.append(record)
        }
        return record
      }

      func saveShortcutPhotoDraft(
        _ photo: AgentPhotoReview.Details, fingerprint: String, source: String
      ) throws -> DraftRecord? {
        guard photo.review != .sensitive else { return nil }
        guard let repository else { throw LedgerRepository.RepositoryError.storageFailure }
        var draft = Draft(convention: .preferred)
        draft.suggestPhotoFields(photo, source: source, includeDate: true)
        draft.retainPhotoFingerprints([fingerprint])
        let id = try repository.insertShortcutPhotoDraft(
          DraftRecord(id: UUID(), draft: draft, shortcutReviewRequested: true),
          fingerprint: fingerprint)
        try refreshFromRepository()
        return id.flatMap { self.draft(id: $0) }
      }

      func refreshFromRepository() throws {
        guard let repository else { return }
        let snapshot = try repository.editorSnapshot()
        drafts = snapshot.drafts
        records = snapshot.records
      }

      func takeShortcutReview() throws -> DraftRecord? {
        guard let repository,
          let pending = drafts.last(where: { $0.shortcutReviewRequested == true }),
          let delivered = try repository.takeEditorShortcutReview(id: pending.id)
        else { return nil }
        if let index = drafts.firstIndex(where: { $0.id == delivered.id }) {
          drafts[index] = delivered
        }
        return delivered
      }

      func deleteDraft(_ record: DraftRecord) throws {
        guard self.draft(id: record.id)?.revision == record.revision else {
          throw PreviewError.stale
        }
        try repository?.deleteEditorDraft(id: record.id, revision: record.revision)
        removeDraft(id: record.id)
      }

      func deleteRecord(_ record: Record) throws {
        guard records.first(where: { $0.id == record.id })?.version == record.version
        else { throw PreviewError.stale }
        try repository?.delete(id: record.id, expectedVersion: record.version, removeHistory: true)
        records.removeAll { $0.id == record.id }
        for index in records.indices {
          records[index].possibleDuplicateOf.removeAll { $0 == record.id }
        }
      }

      func editRecord(_ before: Record, with draft: Draft) throws -> Draft {
        guard draft.canCompleteTransaction,
          let index = records.firstIndex(where: {
            $0.id == before.id && $0.version == before.version
          })
        else { throw PreviewError.stale }
        let accepted = try draft.accepted()
        guard accepted != records[index].draft else { return accepted }
        return try replaceRecord(at: index, with: accepted, completingDraftID: nil)
      }

      func makePreview(_ draft: Draft, completingDraftID: UUID? = nil) throws -> Preview {
        trace("makePreview sourceLen=\(draft.source.count) catLen=\(draft.category.count)")
        activePreview = nil
        activeDuplicateStateID = nil
        activeOverwritePreview = nil
        guard !unavailable else { throw LedgerRepository.RepositoryError.storageFailure }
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

      /// Manual synthetic duplicate check.
      ///
      /// Candidates are existing in-memory completed records with the same economic interpretation
      /// (amount/currency/direction/meaning). No provider identity.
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

    }
  }
#endif
