import Foundation

extension ManualEntry {
  /// Keeps editor state in memory and commits entries to the account on the server.
  final class Store {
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
    let persistence: (any ManualEntryPersistence)?
    private(set) var unavailable: Bool
    /// Bumped by every local write, so a load that started earlier is discarded.
    private var generation = 0
    var isDurable: Bool { persistence != nil }
    var activePreview: Preview?
    var activeDuplicateStateID: UUID?
    var activeOverwritePreview: OverwritePreview?

    init(unavailable: Bool = false, persistence: (any ManualEntryPersistence)? = nil) {
      self.persistence = persistence
      self.unavailable = unavailable
    }

    /// Without a server address, or in a scripted Debug run, entries stay in memory only.
    static func forApp() -> Store {
      #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if !ServerAPIConfiguration.isConfigured
          || arguments.contains(where: { $0.hasPrefix("-prototype-") || $0.hasPrefix("-debug-") })
        {
          return Store()
        }
      #endif
      guard let api = ServerAPIConfiguration.makeClient() else {
        return Store(unavailable: true)
      }
      return Store(persistence: ServerManualEntries(api: api))
    }

    /// Replaces the in-memory copy with the account's entries.
    ///
    /// Unchanged entries keep their
    /// local identity, so an open editor stays valid.
    func load() async {
      guard let persistence else { return }
      let started = generation
      do {
        let snapshot = try await persistence.load()
        guard started == generation else { return }
        drafts = snapshot.drafts.map { loaded in
          drafts.first {
            $0.id == loaded.id && $0.serverRevision == loaded.serverRevision
          } ?? loaded
        }
        records = snapshot.records.map { loaded in
          records.first { $0.id == loaded.id && $0.version == loaded.version } ?? loaded
        }
        unavailable = false
      } catch {
        unavailable = records.isEmpty && drafts.isEmpty
      }
    }

    /// Saves first and changes memory only afterwards.
    ///
    /// A failed write reloads, because the
    /// server may hold a newer revision or may have stored the write before the reply was lost.
    func persist(
      _ write: @MainActor (any ManualEntryPersistence) async throws -> Void
    ) async throws {
      guard let persistence else { return }
      generation += 1
      do {
        try await write(persistence)
        generation += 1
      } catch {
        await load()
        if error as? ServerAPIError == .quotaExceeded { throw StorageError.full }
        throw error
      }
    }

    /// A photo already used by another entry is not recorded a second time.
    func checkPhotoOwnership(_ draft: Draft, owner: UUID?, completing: UUID?) throws {
      let fingerprints = Set(draft.photoFingerprints ?? [])
      guard !fingerprints.isEmpty else { return }
      let others =
        drafts.filter { $0.id != owner && $0.id != completing }.map(\.draft)
        + records.filter { $0.id != owner }.map(\.draft)
      guard others.allSatisfy({ fingerprints.isDisjoint(with: $0.photoFingerprints ?? []) })
      else { throw StorageError.photoAlreadyCaptured }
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

    func writeDraft(_ draft: Draft, id: UUID?, expectedRevision: UUID? = nil) async throws
      -> DraftRecord
    {
      guard !unavailable else { throw StorageError.unavailable }
      let old = id.flatMap { self.draft(id: $0) }
      if id != nil, old?.revision != expectedRevision || old == nil { throw PreviewError.stale }
      try checkPhotoOwnership(draft, owner: old?.id, completing: nil)
      var record = DraftRecord(
        id: old?.id ?? UUID(), draft: draft, serverRevision: old?.serverRevision ?? 0)
      let sent = record
      try await persist { try await $0.saveDraft(sent) }
      record.serverRevision += 1
      if let index = drafts.firstIndex(where: { $0.id == record.id }) {
        drafts[index] = record
      } else {
        drafts.append(record)
      }
      return record
    }

    func deleteDraft(_ record: DraftRecord) async throws {
      guard self.draft(id: record.id)?.revision == record.revision else {
        throw PreviewError.stale
      }
      try await persist { try await $0.delete(id: record.id, revision: record.serverRevision) }
      removeDraft(id: record.id)
    }

    func deleteRecord(_ record: Record) async throws {
      guard records.first(where: { $0.id == record.id })?.version == record.version
      else { throw PreviewError.stale }
      try await persist { try await $0.delete(id: record.id, revision: Int(record.version)) }
      records.removeAll { $0.id == record.id }
      for index in records.indices {
        records[index].possibleDuplicateOf.removeAll { $0 == record.id }
      }
      // The server gave a new revision to every entry that linked to this one.
      await load()
    }

    func editRecord(_ before: Record, with draft: Draft) async throws -> Draft {
      guard draft.canCompleteTransaction,
        let index = records.firstIndex(where: {
          $0.id == before.id && $0.version == before.version
        })
      else { throw PreviewError.stale }
      let accepted = try draft.accepted()
      guard accepted != records[index].draft else { return accepted }
      return try await replaceRecord(at: index, with: accepted, completingDraftID: nil)
    }

    func makePreview(_ draft: Draft, completingDraftID: UUID? = nil) throws -> Preview {
      trace("makePreview sourceLen=\(draft.source.count) catLen=\(draft.category.count)")
      activePreview = nil
      activeDuplicateStateID = nil
      activeOverwritePreview = nil
      guard !unavailable else { throw StorageError.unavailable }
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
