#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension SyntheticManualEntryView {
    func dismissOverwritePreview() {
      store.cancelOverwritePreview()
    }

    func applyDuplicateStale() {
      store.cancelOverwritePreview()
      store.cancelDuplicateReview()
      overwritePreview = nil
      duplicateState = nil
      duplicateNotice = nil
      duplicateStaleMessage = locale.appString("entry.duplicate.stale")
    }

    @ViewBuilder
    func overwriteFields(_ draft: SyntheticManualEntry.Draft, prefix: String) -> some View {
      let amount = formattedAmount(draft)
      LabeledContent("entry.amount.section", value: amount)
        .accessibilityIdentifier("entry.overwrite.\(prefix).amount")
        .accessibilityValue(amount)
      LabeledContent(
        "entry.review.amountStatus",
        value: draft.amountConfirmed
          ? locale.appString("entry.status.selected")
          : locale.appString("entry.status.unreviewed"))
      let dir = directionLabel(draft.direction)
      LabeledContent("entry.direction", value: dir)
        .accessibilityIdentifier("entry.overwrite.\(prefix).direction")
        .accessibilityValue(dir)
      LabeledContent(
        "entry.review.directionStatus",
        value: confirmationLabel(
          confirmed: draft.directionConfirmed, unresolved: draft.direction == .unresolved))
      let meaning = meaningLabel(draft.meaning)
      LabeledContent("entry.meaning", value: meaning)
        .accessibilityIdentifier("entry.overwrite.\(prefix).meaning")
        .accessibilityValue(meaning)
      LabeledContent(
        "entry.review.meaningStatus",
        value: confirmationLabel(
          confirmed: draft.meaningConfirmed, unresolved: draft.meaning == .unresolved))
      LabeledContent("entry.category.section", value: displayOptional(draft.category))
        .accessibilityIdentifier("entry.overwrite.\(prefix).category")
        .accessibilityValue(accessibilityOptional(draft.category))
      LabeledContent(
        "entry.review.categoryStatus",
        value: confirmationLabel(
          confirmed: draft.categoryConfirmed,
          unresolved: draft.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
      LabeledContent("entry.note", value: displayOptional(draft.note))
        .accessibilityIdentifier("entry.overwrite.\(prefix).note")
        .accessibilityValue(accessibilityOptional(draft.note))
      LabeledContent("entry.account", value: displayOptional(draft.account))
        .accessibilityIdentifier("entry.overwrite.\(prefix).account")
        .accessibilityValue(accessibilityOptional(draft.account))
      LabeledContent("entry.source", value: displayOptional(draft.source))
        .accessibilityIdentifier("entry.overwrite.\(prefix).source")
        .accessibilityValue(accessibilityOptional(draft.source))
      let date = draft.dateText(locale: locale)
      LabeledContent("entry.date", value: date)
        .accessibilityIdentifier("entry.overwrite.\(prefix).date")
        .accessibilityValue(date)
      LabeledContent("entry.timezone", value: draft.timeZoneID)
        .accessibilityIdentifier("entry.overwrite.\(prefix).timezone")
        .accessibilityValue(draft.timeZoneID)
    }

    func formattedAmount(_ draft: SyntheticManualEntry.Draft) -> String {
      guard let parsed = try? draft.parsed(), case .suggested(let money) = parsed.amount else {
        let amountText = draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        return amountText.isEmpty ? "—" : "\(amountText) \(draft.currency)"
      }
      return MinorUnitText.string(
        minorUnits: money.minorUnits, currencyCode: money.currencyCode, locale: locale)
    }

    func directionLabel(_ direction: SyntheticManualEntry.Direction) -> String {
      switch direction {
      case .unresolved: return locale.appString("entry.direction.unresolved")
      case .inflow: return locale.appString("entry.direction.inflow")
      case .outflow: return locale.appString("entry.direction.outflow")
      }
    }

    func meaningLabel(_ meaning: SyntheticManualEntry.Meaning) -> String {
      let key: String
      switch meaning {
      case .unresolved: key = "entry.meaning.unresolved"
      case .expense: key = "entry.meaning.expense"
      case .income: key = "entry.meaning.income"
      case .transfer: key = "entry.meaning.transfer"
      case .refund: key = "entry.meaning.refund"
      }
      return locale.appString(String.LocalizationValue(key))
    }

    func confirmationLabel(confirmed: Bool, unresolved: Bool) -> String {
      if unresolved { return locale.appString("entry.status.unreviewed") }
      return confirmed
        ? locale.appString("entry.status.selected")
        : locale.appString("entry.status.suggested")
    }

    func displayOptional(_ value: String) -> String {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? "—" : trimmed
    }

    /// Accessibility value for optional text: preserves the actual value, or a localized "Not
    /// provided" for blank values (visual display remains an em dash).
    func accessibilityOptional(_ value: String) -> String {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? locale.appString("entry.value.notProvided") : trimmed
    }

    func candidateSummary(_ match: SyntheticManualEntry.DuplicateMatch)
      -> String
    {
      let amount = MinorUnitText.string(
        minorUnits: match.value.minorUnits, currencyCode: match.value.currencyCode, locale: locale)
      let dir = directionLabel(match.draft.direction)
      let meaning = meaningLabel(match.draft.meaning)
      return "\(amount) · \(dir) / \(meaning)"
    }

    func recordDebugSummary(_ record: SyntheticManualEntry.Record) -> String {
      let amount = MinorUnitText.string(
        minorUnits: record.value.minorUnits, currencyCode: record.value.currencyCode, locale: locale
      )
      let note = record.draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
      let cat = record.draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
      let account = record.draft.account.trimmingCharacters(in: .whitespacesAndNewlines)
      let source = record.draft.source.trimmingCharacters(in: .whitespacesAndNewlines)
      let date = record.draft.dateText(locale: Locale(identifier: "en_US_POSIX"))
      return [
        "v=\(record.version)",
        "amount=\(amount)",
        "dir=\(record.value.direction.rawValue)",
        "meaning=\(record.value.meaning.rawValue)",
        "note=\(note.isEmpty ? "<empty>" : note)",
        "cat=\(cat.isEmpty ? "<empty>" : cat)",
        "account=\(account.isEmpty ? "<empty>" : account)",
        "source=\(source.isEmpty ? "<empty>" : source)",
        "tz=\(record.draft.timeZoneID)",
        "date=\(date)",
        "revisions=\(record.revisions.count)",
      ].joined(separator: " | ")
    }

    func candidateDetails(_ match: SyntheticManualEntry.DuplicateMatch)
      -> String
    {
      var parts: [String] = [match.draft.dateText(locale: locale)]
      let note = match.draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
      if !note.isEmpty { parts.append(note) }
      let cat = match.draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
      if !cat.isEmpty { parts.append(cat) }
      return parts.joined(separator: " · ")
    }

    @ViewBuilder var duplicateReviewSheet: some View {
      if let dup = duplicateState {
        NavigationStack {
          Form {
            Section {
              Label("entry.duplicate.title", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
              Text("entry.duplicate.message").font(.footnote).foregroundStyle(.secondary)
            }
            Section("entry.duplicate.candidates") {
              ForEach(dup.matches) { match in
                duplicateCandidateButton(match)
              }
            }
            if let duplicateNotice {
              Section {
                Text(duplicateNotice)
                  .font(.footnote)
                  .foregroundStyle(.red)
                  .accessibilityFocused($errorFocus, equals: .duplicateNotice)
              }
            }
            Section {
              duplicateReviewActions(dup)
            } footer: {
              Text("entry.duplicate.addSeparately.warning").font(.footnote)
            }
          }
          .navigationTitle("entry.duplicate.reviewTitle")
          .navigationBarTitleDisplayMode(.inline)
        }
      }
    }

    func duplicateCandidateButton(_ match: SyntheticManualEntry.DuplicateMatch) -> some View {
      Button {
        selectedDuplicateCandidateID = match.id
      } label: {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 2) {
            Text(candidateSummary(match))
              .foregroundStyle(.primary)
            Text(candidateDetails(match))
              .font(.footnote)
              .foregroundStyle(.secondary)
          }
          Spacer()
          if selectedDuplicateCandidateID == match.id {
            Image(systemName: "checkmark")
              .accessibilityHidden(true)
          }
        }
      }
      .accessibilityAddTraits(
        selectedDuplicateCandidateID == match.id ? .isSelected : []
      )
      .accessibilityIdentifier("entry.duplicate.candidate.\(match.id.uuidString)")
    }

    @ViewBuilder func duplicateReviewActions(
      _ dup: SyntheticManualEntry.DuplicateReviewState
    ) -> some View {
      Button("entry.duplicate.overwritePreview") {
        previewDuplicateOverwrite(dup)
      }
      .accessibilityIdentifier("entry.duplicate.overwrite")
      Button("entry.duplicate.addSeparately") {
        addDuplicateSeparately(dup)
      }
      .accessibilityIdentifier("entry.duplicate.addSeparately")
      Button("entry.duplicate.cancel", role: .cancel) {
        store.cancelDuplicateReview()
        duplicateState = nil
        duplicateNotice = nil
      }
      .accessibilityIdentifier("entry.duplicate.cancel")
    }

    func previewDuplicateOverwrite(_ dup: SyntheticManualEntry.DuplicateReviewState) {
      guard let selected = selectedDuplicateCandidateID else {
        let notice = locale.appString("entry.duplicate.selectCandidate")
        duplicateNotice = notice
        errorFocus = .duplicateNotice
        AccessibilityNotification.Announcement(notice).post()
        return
      }
      do {
        let preview = try store.makeOverwritePreview(
          dup, candidateID: selected, currentDraft: draft)
        duplicateNotice = nil
        overwritePreview = preview
        duplicateState = nil
      } catch {
        applyDuplicateStale()
      }
    }

    func addDuplicateSeparately(_ dup: SyntheticManualEntry.DuplicateReviewState) {
      do {
        let accepted = try store.addSeparately(
          dup, currentDraft: draft, completingDraftID: currentDraftID)
        duplicateState = nil
        duplicateNotice = nil
        duplicateStaleMessage = nil
        applyAccepted(accepted)
      } catch {
        applyDuplicateStale()
      }
    }

    func overwritePreviewSheet(_ preview: SyntheticManualEntry.OverwritePreview) -> some View {
      NavigationStack {
        Form {
          Section("entry.duplicate.before") {
            overwriteFields(preview.beforeDraft, prefix: "before")
          }
          Section("entry.duplicate.after") {
            overwriteFields(preview.afterDraft, prefix: "after")
          }
          Section {
            Text("entry.duplicate.overwriteHistoryNote").font(.footnote).foregroundStyle(
              .secondary)
          }
        }
        .navigationTitle("entry.duplicate.overwritePreviewTitle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("action.cancel") {
              store.cancelOverwritePreview()
              store.cancelDuplicateReview()
              overwritePreview = nil
            }
            .accessibilityIdentifier("entry.duplicate.overwrite.cancel")
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("entry.duplicate.overwriteConfirm") {
              confirmOverwrite(preview)
            }
            .accessibilityIdentifier("entry.duplicate.overwrite.confirm")
          }
        }
      }
    }

    func confirmOverwrite(_ preview: SyntheticManualEntry.OverwritePreview) {
      do {
        let accepted = try store.commitOverwrite(
          preview, currentDraft: draft, completingDraftID: currentDraftID)
        overwritePreview = nil
        duplicateState = nil
        duplicateNotice = nil
        duplicateStaleMessage = nil
        applyAccepted(accepted)
      } catch {
        applyDuplicateStale()
      }
    }

  }

#endif
