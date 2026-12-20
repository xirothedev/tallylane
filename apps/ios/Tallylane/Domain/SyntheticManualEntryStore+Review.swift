import Foundation

#if DEBUG
  extension SyntheticManualEntry.MemoryStore {
    func makeOverwritePreview(
      _ state: SyntheticManualEntry.DuplicateReviewState, candidateID: UUID,
      currentDraft: SyntheticManualEntry.Draft
    ) throws -> SyntheticManualEntry.OverwritePreview {
      trace(
        "makeOverwritePreview sourceLen=\(currentDraft.source.count) "
          + "catLen=\(currentDraft.category.count)"
      )
      activeOverwritePreview = nil
      guard activeDuplicateStateID == state.id, currentDraft == state.draft else {
        throw SyntheticManualEntry.DuplicateError.stale
      }
      guard case .overwrite(let plan) = try state.review.plan(.overwrite(candidateID)) else {
        throw SyntheticManualEntry.DuplicateError.invalidCandidate
      }
      // Revalidate candidate still exists at same version/value.
      guard let record = records.first(where: { $0.id == candidateID }),
        record.version == plan.expectedVersion,
        record.value == plan.before
      else { throw SyntheticManualEntry.DuplicateError.stale }
      let beforeDraft = record.draft
      let afterDraft = try currentDraft.accepted()
      let preview = SyntheticManualEntry.OverwritePreview(
        stateID: state.id, completingDraftID: state.completingDraftID,
        completingDraftRevision: state.completingDraftRevision,
        plan: plan, draft: currentDraft, beforeDraft: beforeDraft, afterDraft: afterDraft)
      activeOverwritePreview = preview
      return preview
    }

    @discardableResult
    func commitOverwrite(
      _ preview: SyntheticManualEntry.OverwritePreview, currentDraft: SyntheticManualEntry.Draft,
      completingDraftID: UUID? = nil
    ) throws -> SyntheticManualEntry.Draft {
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
        throw SyntheticManualEntry.DuplicateError.stale
      }
      guard currentDraft.canCompleteTransaction else {
        activeOverwritePreview = nil
        activeDuplicateStateID = nil
        throw SyntheticManualEntry.PreviewError.incompleteForTransaction
      }
      let accepted = try currentDraft.accepted()
      guard let index = records.firstIndex(where: { $0.id == preview.plan.transactionID }) else {
        activeOverwritePreview = nil
        activeDuplicateStateID = nil
        throw SyntheticManualEntry.DuplicateError.stale
      }
      let existing = records[index]
      guard existing.version == preview.plan.expectedVersion,
        existing.value == preview.plan.before
      else {
        activeOverwritePreview = nil
        activeDuplicateStateID = nil
        throw SyntheticManualEntry.DuplicateError.stale
      }
      _ = try replaceRecord(at: index, with: accepted, completingDraftID: completingDraftID)
      activeOverwritePreview = nil
      activeDuplicateStateID = nil
      return accepted
    }

    func replaceRecord(
      at index: Int, with proposal: SyntheticManualEntry.Draft, completingDraftID: UUID?
    )
      throws -> SyntheticManualEntry.Draft
    {
      let existing = records[index]
      let completing = completingDraftID.flatMap { self.draft(id: $0) }
      var accepted = proposal
      accepted.retainPhotoFingerprints(existing.draft.photoFingerprints ?? [])
      accepted.retainPhotoFingerprints(completing?.draft.photoFingerprints ?? [])
      let (version, overflow) = existing.version.addingReportingOverflow(1)
      guard !overflow else { throw LedgerRepository.RepositoryError.conflict }
      let value = try accepted.ledgerValue()
      let revision = SyntheticManualEntry.Revision(
        before: existing.value, after: value, beforeDraft: existing.draft,
        afterDraft: accepted, origin: "manual", time: Date())
      let updated = SyntheticManualEntry.Record(
        id: existing.id, draft: accepted, reviewed: try accepted.reviewed(), value: value,
        version: version, revisions: existing.revisions + [revision],
        possibleDuplicateOf: existing.possibleDuplicateOf)
      try repository?.writeEditorRecord(
        updated, replacing: existing.version,
        completing: completing)
      records[index] = updated
      if let completingDraftID { removeDraft(id: completingDraftID) }
      return accepted
    }

    @discardableResult
    func addSeparately(
      _ state: SyntheticManualEntry.DuplicateReviewState, currentDraft: SyntheticManualEntry.Draft,
      completingDraftID: UUID? = nil
    ) throws -> SyntheticManualEntry.Draft {
      guard activeDuplicateStateID == state.id, currentDraft == state.draft,
        state.completingDraftID == completingDraftID,
        completingDraftID.map({
          self.draft(id: $0)?.revision == state.completingDraftRevision
        }) ?? true
      else { throw SyntheticManualEntry.DuplicateError.stale }
      // Revalidate candidates still exist at same versions (possible-match links must point to real in-memory records).
      for match in state.matches {
        guard let record = records.first(where: { $0.id == match.id }),
          record.version == match.version,
          record.value == match.value
        else {
          activeDuplicateStateID = nil
          throw SyntheticManualEntry.DuplicateError.stale
        }
      }
      guard case .addSeparately(_, let linked, _) = try state.review.plan(.addSeparately) else {
        activeDuplicateStateID = nil
        throw SyntheticManualEntry.DuplicateError.stale
      }
      let matches = state.matches.filter { linked.contains($0.id) }
      let accepted = try acceptNewRecord(
        from: currentDraft, completingDraftID: completingDraftID, matching: matches)
      activeDuplicateStateID = nil
      activeOverwritePreview = nil
      return accepted
    }

    @discardableResult
    func accept(
      _ preview: SyntheticManualEntry.Preview, currentDraft: SyntheticManualEntry.Draft,
      completingDraftID: UUID? = nil
    ) throws
      -> SyntheticManualEntry.Draft
    {
      guard let active = activePreview, active.id == preview.id,
        active.draft == preview.draft, currentDraft == active.draft,
        active.completingDraftID == completingDraftID,
        completingDraftID.map({
          self.draft(id: $0)?.revision == active.completingDraftRevision
        }) ?? true
      else {
        activePreview = nil
        throw SyntheticManualEntry.PreviewError.stale
      }
      guard active.draft.canCompleteTransaction else {
        activePreview = nil
        throw SyntheticManualEntry.PreviewError.incompleteForTransaction
      }
      let accepted = try acceptNewRecord(
        from: active.draft, completingDraftID: completingDraftID, matching: [])
      activePreview = nil
      return accepted
    }

    @discardableResult
    func acceptNewRecord(
      from draft: SyntheticManualEntry.Draft, completingDraftID: UUID?,
      matching: [SyntheticManualEntry.DuplicateMatch]
    ) throws -> SyntheticManualEntry.Draft {
      let accepted = try draft.accepted()
      let reviewed = try accepted.reviewed()
      guard let amount = reviewed.amount.confirmedValue, amount.minorUnits != 0,
        reviewed.direction.confirmedValue != nil,
        reviewed.meaning.confirmedValue != nil
      else {
        throw SyntheticManualEntry.PreviewError.incompleteForTransaction
      }
      let value = try accepted.ledgerValue()
      let completing = completingDraftID.flatMap { self.draft(id: $0) }
      let record = SyntheticManualEntry.Record(
        id: UUID(), draft: accepted, reviewed: reviewed, value: value, version: 1,
        revisions: [], possibleDuplicateOf: matching.map(\.id))
      try repository?.writeEditorRecord(
        record, replacing: nil, completing: completing,
        matches: matching.map { ($0.id, $0.version) })
      records.append(record)
      if let completingDraftID { removeDraft(id: completingDraftID) }
      return accepted
    }
  }
#endif
