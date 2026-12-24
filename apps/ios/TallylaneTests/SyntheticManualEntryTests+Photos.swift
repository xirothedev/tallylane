#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  extension SyntheticManualEntryTests {
    func testShortcutPhotoCanBeRetriedWithoutOverwritingOrRecreatingDraft() async throws {
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      let url = root.appending(path: "ledger.sqlite")
      let fingerprint = AgentPhotoReview.fingerprint(for: Data("Synthetic receipt".utf8))
      let photo = AgentPhotoReview.Details(review: .suggestion(amount: 42_000, inflow: false))
      let id = try persistEditedShortcutPhotoDraft(
        url: url, photo: photo, fingerprint: fingerprint)
      try reopenAndAcceptShortcutPhotoDraft(
        url: url, photo: photo, fingerprint: fingerprint, draftID: id)
    }

    private func persistEditedShortcutPhotoDraft(
      url: URL, photo: AgentPhotoReview.Details, fingerprint: String
    ) throws -> UUID {
      let store = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let imported = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Transaction photo")
      )
      let id = imported.id
      XCTAssertEqual(imported.draft.amountText, "42000")
      XCTAssertEqual(imported.draft.direction, .outflow)
      XCTAssertFalse(imported.draft.directionConfirmed)
      XCTAssertEqual(imported.draft.meaning, .unresolved)
      XCTAssertTrue(store.records.isEmpty)
      var edited = imported.draft
      edited.note = "My corrected note"
      _ = try store.writeDraft(edited, id: id, expectedRevision: imported.revision)
      return id
    }

    private func reopenAndAcceptShortcutPhotoDraft(
      url: URL, photo: AgentPhotoReview.Details, fingerprint: String, draftID: UUID
    ) throws {
      let store = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let pending = try XCTUnwrap(store.takeShortcutReview())
      XCTAssertEqual(pending.id, draftID)
      XCTAssertEqual(pending.draft.note, "My corrected note")
      XCTAssertNil(try store.takeShortcutReview())
      let reopened = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Transaction photo"))
      XCTAssertEqual(reopened.id, draftID)
      XCTAssertEqual(try store.takeShortcutReview()?.id, draftID)
      XCTAssertEqual(reopened.draft.note, "My corrected note")
      XCTAssertEqual(store.drafts.map(\.id), [draftID])
      var final = reopened.draft
      final.selectDirection(.outflow)
      final.selectMeaning(.expense)
      let preview = try store.makePreview(final, completingDraftID: draftID)
      try store.accept(preview, currentDraft: final, completingDraftID: draftID)
      XCTAssertNil(
        try store.saveShortcutPhotoDraft(
          photo, fingerprint: fingerprint, source: "Transaction photo"))
      XCTAssertTrue(store.drafts.isEmpty)
      let recorded = try XCTUnwrap(store.records.first)
      XCTAssertNotEqual(recorded.id, draftID)
      try store.deleteRecord(recorded)
      try reimportShortcutPhotoAfterDeletion(
        store: store, photo: photo, fingerprint: fingerprint, originalDraftID: draftID,
        recordedID: recorded.id)
    }

    private func reimportShortcutPhotoAfterDeletion(
      store: SyntheticManualEntry.MemoryStore, photo: AgentPhotoReview.Details, fingerprint: String,
      originalDraftID: UUID, recordedID: UUID
    ) throws {
      let reimported = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Transaction photo"))
      XCTAssertNotEqual(reimported.id, originalDraftID)
      var reentered = reimported.draft
      reentered.selectDirection(.outflow)
      reentered.selectMeaning(.expense)
      let retry = try store.makePreview(reentered, completingDraftID: reimported.id)
      try store.accept(retry, currentDraft: reentered, completingDraftID: reimported.id)
      XCTAssertNotEqual(store.records.first?.id, recordedID)
      XCTAssertEqual(store.records.count, 1)
    }

    func testPickerCannotSaveOrConfirmAnImageImportedByShortcutAfterScanning() throws {
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      let url = root.appending(path: "ledger.sqlite")
      let picker = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let shortcut = try SyntheticManualEntry.MemoryStore(repository: LedgerRepository(url: url))
      let photo = AgentPhotoReview.Details(review: .suggestion(amount: 42_000, inflow: false))
      let fingerprint = AgentPhotoReview.fingerprint(for: Data("Same photo".utf8))
      var picked = SyntheticManualEntry.Draft()
      picked.suggestPhotoFields(photo, source: "Photo picker", includeDate: true)
      picked.retainPhotoFingerprints([fingerprint])
      picked.selectDirection(.outflow)
      picked.selectMeaning(.expense)
      let preview = try picker.makePreview(picked)
      let imported = try XCTUnwrap(
        shortcut.saveShortcutPhotoDraft(photo, fingerprint: fingerprint, source: "Shortcut"))
      XCTAssertThrowsError(try picker.writeDraft(picked, id: nil)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .photoAlreadyCaptured)
      }
      XCTAssertThrowsError(try picker.accept(preview, currentDraft: picked)) {
        XCTAssertEqual($0 as? LedgerRepository.RepositoryError, .photoAlreadyCaptured)
      }
      try picker.refreshFromRepository()
      XCTAssertEqual(picker.drafts.map(\.id), [imported.id])
      XCTAssertTrue(picker.records.isEmpty)
    }

    func testPhotoOverwriteRetainsFingerprintsFromTheRecordAndCompletingDraft() throws {
      let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: root) }
      let repository = try LedgerRepository(url: root.appending(path: "ledger.sqlite"))
      let store = try SyntheticManualEntry.MemoryStore(repository: repository)
      let photo = AgentPhotoReview.Details(review: .suggestion(amount: 42_000, inflow: false))
      let first = AgentPhotoReview.fingerprint(for: Data("First photo".utf8))
      let second = AgentPhotoReview.fingerprint(for: Data("Second photo".utf8))
      var picked = SyntheticManualEntry.Draft()
      picked.suggestPhotoFields(photo, source: "Transaction photo", includeDate: true)
      picked.retainPhotoFingerprints([first])
      let saved = try store.writeDraft(picked, id: nil)
      let reopened = try store.saveShortcutPhotoDraft(photo, fingerprint: first, source: "Photo")
      XCTAssertEqual(reopened?.id, saved.id)
      picked.selectDirection(.outflow)
      picked.selectMeaning(.expense)
      let preview = try store.makePreview(picked, completingDraftID: saved.id)
      try store.accept(preview, currentDraft: picked, completingDraftID: saved.id)
      let original = try XCTUnwrap(store.records.first)

      let imported = try XCTUnwrap(
        store.saveShortcutPhotoDraft(photo, fingerprint: second, source: "Photo"))
      var replacement = imported.draft
      replacement.date = picked.date
      replacement.selectDirection(.outflow)
      replacement.selectMeaning(.expense)
      let duplicate = try XCTUnwrap(
        store.assessManualDuplicate(for: replacement, completingDraftID: imported.id))
      let overwrite = try store.makeOverwritePreview(
        duplicate, candidateID: original.id, currentDraft: replacement)
      try store.commitOverwrite(
        overwrite, currentDraft: replacement, completingDraftID: imported.id)

      XCTAssertNil(try store.saveShortcutPhotoDraft(photo, fingerprint: first, source: "Photo"))
      XCTAssertNil(try store.saveShortcutPhotoDraft(photo, fingerprint: second, source: "Photo"))
      XCTAssertEqual(store.records.map(\.id), [original.id])
      XCTAssertTrue(store.drafts.isEmpty)
    }

  }
#endif
