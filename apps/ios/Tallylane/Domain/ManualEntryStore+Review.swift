import Foundation

extension ManualEntry.Store {
  func makeOverwritePreview(
    _ state: ManualEntry.DuplicateReviewState, candidateID: UUID,
    currentDraft: ManualEntry.Draft
  ) throws -> ManualEntry.OverwritePreview {
    trace(
      "makeOverwritePreview sourceLen=\(currentDraft.source.count) "
        + "catLen=\(currentDraft.category.count)"
    )
    activeOverwritePreview = nil
    guard activeDuplicateStateID == state.id, currentDraft == state.draft else {
      throw ManualEntry.DuplicateError.stale
    }
    guard case .overwrite(let plan) = try state.review.plan(.overwrite(candidateID)) else {
      throw ManualEntry.DuplicateError.invalidCandidate
    }
    // Revalidate candidate still exists at same version/value.
    guard let record = records.first(where: { $0.id == candidateID }),
      record.version == plan.expectedVersion,
      record.value == plan.before
    else { throw ManualEntry.DuplicateError.stale }
    let beforeDraft = record.draft
    let afterDraft = try currentDraft.accepted()
    let preview = ManualEntry.OverwritePreview(
      stateID: state.id, completingDraftID: state.completingDraftID,
      completingDraftRevision: state.completingDraftRevision,
      plan: plan, draft: currentDraft, beforeDraft: beforeDraft, afterDraft: afterDraft)
    activeOverwritePreview = preview
    return preview
  }

  @discardableResult
  func commitOverwrite(
    _ preview: ManualEntry.OverwritePreview, currentDraft: ManualEntry.Draft,
    completingDraftID: UUID? = nil
  ) async throws -> ManualEntry.Draft {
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
      throw ManualEntry.DuplicateError.stale
    }
    guard currentDraft.canCompleteTransaction else {
      activeOverwritePreview = nil
      activeDuplicateStateID = nil
      throw ManualEntry.PreviewError.incompleteForTransaction
    }
    let accepted = try currentDraft.accepted()
    guard let index = records.firstIndex(where: { $0.id == preview.plan.transactionID }) else {
      activeOverwritePreview = nil
      activeDuplicateStateID = nil
      throw ManualEntry.DuplicateError.stale
    }
    let existing = records[index]
    guard existing.version == preview.plan.expectedVersion,
      existing.value == preview.plan.before
    else {
      activeOverwritePreview = nil
      activeDuplicateStateID = nil
      throw ManualEntry.DuplicateError.stale
    }
    _ = try await replaceRecord(at: index, with: accepted, completingDraftID: completingDraftID)
    activeOverwritePreview = nil
    activeDuplicateStateID = nil
    return accepted
  }

  func replaceRecord(
    at index: Int, with proposal: ManualEntry.Draft, completingDraftID: UUID?
  ) async throws -> ManualEntry.Draft {
    let existing = records[index]
    let completing = completingDraftID.flatMap { self.draft(id: $0) }
    var accepted = proposal
    accepted.retainPhotoFingerprints(existing.draft.photoFingerprints ?? [])
    accepted.retainPhotoFingerprints(completing?.draft.photoFingerprints ?? [])
    let (version, overflow) = existing.version.addingReportingOverflow(1)
    guard !overflow else { throw ManualEntry.StorageError.conflict }
    let value = try accepted.ledgerValue()
    let revision = ManualEntry.Revision(
      before: existing.value, after: value, beforeDraft: existing.draft,
      afterDraft: accepted, origin: "manual", time: Date())
    let updated = ManualEntry.Record(
      id: existing.id, draft: accepted, reviewed: try accepted.reviewed(), value: value,
      version: version, revisions: existing.revisions + [revision],
      possibleDuplicateOf: existing.possibleDuplicateOf)
    try checkPhotoOwnership(accepted, owner: existing.id, completing: completing?.id)
    try await persist { try await $0.saveRecord(updated, completing: completing) }
    // The list may have been reloaded while the write was in flight.
    upsert(updated)
    if let completingDraftID { removeDraft(id: completingDraftID) }
    return accepted
  }

  private func upsert(_ record: ManualEntry.Record) {
    if let index = records.firstIndex(where: { $0.id == record.id }) {
      records[index] = record
    } else {
      records.append(record)
    }
  }

  @discardableResult
  func addSeparately(
    _ state: ManualEntry.DuplicateReviewState, currentDraft: ManualEntry.Draft,
    completingDraftID: UUID? = nil
  ) async throws -> ManualEntry.Draft {
    guard activeDuplicateStateID == state.id, currentDraft == state.draft,
      state.completingDraftID == completingDraftID,
      completingDraftID.map({
        self.draft(id: $0)?.revision == state.completingDraftRevision
      }) ?? true
    else { throw ManualEntry.DuplicateError.stale }
    // Revalidate candidates still exist at same versions (possible-match links must point to real in-memory records).
    for match in state.matches {
      guard let record = records.first(where: { $0.id == match.id }),
        record.version == match.version,
        record.value == match.value
      else {
        activeDuplicateStateID = nil
        throw ManualEntry.DuplicateError.stale
      }
    }
    guard case .addSeparately(_, let linked, _) = try state.review.plan(.addSeparately) else {
      activeDuplicateStateID = nil
      throw ManualEntry.DuplicateError.stale
    }
    let matches = state.matches.filter { linked.contains($0.id) }
    let accepted = try await acceptNewRecord(
      id: state.id, from: currentDraft, completingDraftID: completingDraftID, matching: matches)
    activeDuplicateStateID = nil
    activeOverwritePreview = nil
    return accepted
  }

  @discardableResult
  func accept(
    _ preview: ManualEntry.Preview, currentDraft: ManualEntry.Draft,
    completingDraftID: UUID? = nil
  ) async throws
    -> ManualEntry.Draft
  {
    guard let active = activePreview, active.id == preview.id,
      active.draft == preview.draft, currentDraft == active.draft,
      active.completingDraftID == completingDraftID,
      completingDraftID.map({
        self.draft(id: $0)?.revision == active.completingDraftRevision
      }) ?? true
    else {
      activePreview = nil
      throw ManualEntry.PreviewError.stale
    }
    guard active.draft.canCompleteTransaction else {
      activePreview = nil
      throw ManualEntry.PreviewError.incompleteForTransaction
    }
    let accepted = try await acceptNewRecord(
      id: preview.id, from: active.draft, completingDraftID: completingDraftID, matching: [])
    activePreview = nil
    return accepted
  }

  @discardableResult
  func acceptNewRecord(
    id: UUID, from draft: ManualEntry.Draft, completingDraftID: UUID?,
    matching: [ManualEntry.DuplicateMatch]
  ) async throws -> ManualEntry.Draft {
    let accepted = try draft.accepted()
    let reviewed = try accepted.reviewed()
    guard let amount = reviewed.amount.confirmedValue, amount.minorUnits != 0,
      reviewed.direction.confirmedValue != nil,
      reviewed.meaning.confirmedValue != nil
    else {
      throw ManualEntry.PreviewError.incompleteForTransaction
    }
    let value = try accepted.ledgerValue()
    let completing = completingDraftID.flatMap { self.draft(id: $0) }
    let record = ManualEntry.Record(
      id: id, draft: accepted, reviewed: reviewed, value: value, version: 1,
      revisions: [], possibleDuplicateOf: matching.map(\.id))
    try checkPhotoOwnership(accepted, owner: id, completing: completing?.id)
    // The preview's identity is the entry's, so retrying after a lost reply cannot add it twice.
    try await persist { try await $0.saveRecord(record, completing: completing) }
    upsert(record)
    if let completingDraftID { removeDraft(id: completingDraftID) }
    return accepted
  }
}
