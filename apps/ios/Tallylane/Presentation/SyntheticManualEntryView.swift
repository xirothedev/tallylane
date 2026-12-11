#if DEBUG
  import Accessibility
  import SwiftUI

  /// Available only through an explicit DEBUG launch argument; the store is in-memory.
  struct SyntheticManualEntryView: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `store` may be shared with the prototype shell so saved drafts stay
    /// reachable after this form closes. `draftID` reopens one saved draft and
    /// `draftsOnly` starts on the filtered draft list.
    init(
      store: SyntheticManualEntry.MemoryStore = SyntheticManualEntry.MemoryStore(),
      draftID: UUID? = nil,
      draftsOnly: Bool = false,
      onDraftsChanged: (() -> Void)? = nil,
      onFinish: (() -> Void)? = nil
    ) {
      self.onDraftsChanged = onDraftsChanged
      self.onFinish = onFinish
      var initialStore = store
      var initialDraft = SyntheticManualEntry.Draft()
      var initialDraftID: UUID?
      var initialDraftsOnly = draftsOnly
      #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let draftID, let record = store.draft(id: draftID) {
          initialDraft = record.draft
          initialDraftID = record.id
          initialDraftsOnly = false
        } else if arguments.contains("--synthetic-duplicate-source-clear-seed")
          || arguments.contains("--synthetic-duplicate-seed")
        {
          do {
            let seeded =
              arguments.contains("--synthetic-duplicate-source-clear-seed")
              ? try SyntheticManualEntry.makeSourceClearSeed()
              : try SyntheticManualEntry.makeDuplicateOverwriteSeed()
            initialStore = seeded.0
            initialDraft = seeded.1
          } catch {
            // A UI-test seed failed; use the empty synthetic store so the test
            // fails on missing content instead of crashing the app.
          }
        }
      #endif
      _store = State(initialValue: initialStore)
      _draft = State(initialValue: initialDraft)
      _currentDraftID = State(initialValue: initialDraftID)
      _draftsOnly = State(initialValue: initialDraftsOnly)
    }
    private let onDraftsChanged: (() -> Void)?
    private let onFinish: (() -> Void)?
    @State private var draft: SyntheticManualEntry.Draft
    @State private var store: SyntheticManualEntry.MemoryStore
    @State private var preview: SyntheticManualEntry.Preview?
    @State private var error: AmountInput.ValidationError?
    @State private var previewStale = false
    @State private var finished = false
    @State private var saved = false
    @State private var savedDraft = false
    @State private var editingDate = false
    @State private var currentDraftID: UUID?
    @State private var suppressDraftChangeReset = false
    @State private var loadedDraftSnapshot: SyntheticManualEntry.Draft?
    @State private var duplicateState: SyntheticManualEntry.MemoryStore.DuplicateReviewState?
    @State private var overwritePreview: SyntheticManualEntry.MemoryStore.OverwritePreview?
    @State private var selectedDuplicateCandidateID: UUID?
    @State private var duplicateNotice: String?
    @State private var duplicateStaleMessage: String?
    @State private var completionNeedsReview = false
    @State private var contextExpanded = false
    @State private var draftsOnly: Bool

    /// Classifies preview acceptance failures so an incomplete review is not
    /// reported as a malformed amount.
    enum PreviewAcceptanceFailure: Equatable {
      case stale
      case incomplete
      case validation(AmountInput.ValidationError)
      case unknown

      init(_ error: Error) {
        switch error {
        case SyntheticManualEntry.MemoryStore.PreviewError.stale: self = .stale
        case SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction:
          self = .incomplete
        case let validation as AmountInput.ValidationError: self = .validation(validation)
        default: self = .unknown
        }
      }
    }
    private enum ErrorFocusField: Hashable {
      case previewStale, validationError, duplicateStale, incomplete, duplicateNotice
    }
    @FocusState private var amountFocused: Bool
    @AccessibilityFocusState private var errorFocus: ErrorFocusField?

    var body: some View {
      if finished {
        AppShell(draftStore: store)
      } else {
        NavigationStack {
          Form {
            if draftsOnly {
              draftsOnlySection
            } else {
              Section {
                Label("entry.synthetic.notice", systemImage: "flask")
                Text("entry.synthetic.detail").font(.footnote).foregroundStyle(.secondary)
              }
              amountSection
              choicesSection
              detailsSection
              draftStatusSection
              actionSection
              draftItemsSection
              debugRecordsSection
            }
          }
          .navigationTitle("entry.title")
          .navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("action.cancel") {
                if let onFinish { onFinish() } else { finished = true }
              }
              .accessibilityIdentifier("entry.cancel")
            }
          }
          .onChange(of: draft.amountText) { _, _ in
            if !isRestoringLoadedDraft { resetAmount() }
          }
          .onChange(of: draft.currency) { _, _ in
            if !isRestoringLoadedDraft { resetAmount() }
          }
          .onChange(of: draft.convention) { _, _ in
            if !isRestoringLoadedDraft { resetAmount() }
          }
          .onChange(of: draft.category) { old, new in
            if !isRestoringLoadedDraft { draft.categoryConfirmed = false }
            #if DEBUG
              if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
                store.traceDraft(field: "category", oldLen: old.count, newLen: new.count)
              }
            #endif
          }
          .onChange(of: draft.source) { old, new in
            #if DEBUG
              if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
                store.traceDraft(field: "source", oldLen: old.count, newLen: new.count)
              }
            #endif
          }
          .onChange(of: draft) { _, _ in
            if suppressDraftChangeReset {
              suppressDraftChangeReset = false
            } else {
              saved = false
              savedDraft = false
            }
            completionNeedsReview = false
            if preview != nil {
              store.cancelPreview()
              preview = nil
              previewStale = true
            }
          }
          .sheet(item: $preview, onDismiss: { store.cancelPreview() }) { item in
            SyntheticEntryPreview(draft: item.draft) {
              do {
                let accepted = try store.accept(
                  item, currentDraft: draft, completingDraftID: currentDraftID)
                preview = nil
                applyAccepted(accepted)
              } catch {
                preview = nil
                switch PreviewAcceptanceFailure(error) {
                case .stale: previewStale = true
                case .incomplete: completionNeedsReview = true
                case .validation(let validation): self.error = validation
                case .unknown: self.error = .malformed
                }
              }
            }
          }
          .sheet(isPresented: $editingDate) {
            NavigationStack {
              Form {
                DatePicker(
                  "entry.date", selection: $draft.date,
                  displayedComponents: [.date, .hourAndMinute]
                )
                .environment(\.timeZone, TimeZone(identifier: draft.timeZoneID) ?? .current)
                .accessibilityIdentifier("entry.date.picker")
                LabeledContent("entry.timezone", value: draft.timeZoneID)
              }
              .navigationTitle("entry.date")
              .navigationBarTitleDisplayMode(.inline)
              .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                  Button("action.close") { editingDate = false }
                    .accessibilityIdentifier("entry.date.done")
                }
              }
            }
          }
          .sheet(
            isPresented: Binding(
              get: { duplicateState != nil },
              set: {
                if !$0 {
                  if overwritePreview == nil { store.cancelDuplicateReview() }
                  duplicateState = nil
                  duplicateNotice = nil
                  selectedDuplicateCandidateID = nil
                }
              })
          ) {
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
                    Button("entry.duplicate.overwritePreview") {
                      guard let selected = selectedDuplicateCandidateID else {
                        let notice = NSLocalizedString(
                          "entry.duplicate.selectCandidate", comment: "")
                        duplicateNotice = notice
                        errorFocus = .duplicateNotice
                        AccessibilityNotification.Announcement(notice).post()
                        return
                      }
                      do {
                        let op = try store.makeOverwritePreview(
                          dup, candidateID: selected, currentDraft: draft)
                        duplicateNotice = nil
                        overwritePreview = op
                        duplicateState = nil
                      } catch {
                        applyDuplicateStale()
                      }
                    }
                    .accessibilityIdentifier("entry.duplicate.overwrite")
                    Button("entry.duplicate.addSeparately") {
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
                    .accessibilityIdentifier("entry.duplicate.addSeparately")
                    Button("entry.duplicate.cancel", role: .cancel) {
                      store.cancelDuplicateReview()
                      duplicateState = nil
                      duplicateNotice = nil
                    }
                    .accessibilityIdentifier("entry.duplicate.cancel")
                  } footer: {
                    Text("entry.duplicate.addSeparately.warning").font(.footnote)
                  }
                }
                .navigationTitle("entry.duplicate.reviewTitle")
                .navigationBarTitleDisplayMode(.inline)
              }
            }
          }
          .sheet(item: $overwritePreview, onDismiss: dismissOverwritePreview) { preview in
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
                  .accessibilityIdentifier("entry.duplicate.overwrite.confirm")
                }
              }
            }
          }
        }
      }
    }

    private var amountSection: some View {
      Section {
        VStack(alignment: .leading, spacing: 4) {
          AmountRowLayout(stack: dynamicTypeSize.isAccessibilitySize) {
            HStack(spacing: 3) {
              Text("entry.amount.section")
              Text("*").foregroundStyle(requiredMarkerColor).accessibilityHidden(true)
            }
            TextField("entry.amount.label", text: $draft.amountText)
              .keyboardType(.numbersAndPunctuation)
              .submitLabel(.done)
              .focused($amountFocused)
              .onSubmit { amountFocused = false }
              .autocorrectionDisabled()
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: .infinity, alignment: .trailing)
              .accessibilityLabel(Text("entry.amount.required"))
              .accessibilityIdentifier("entry.amount")
            (draft.amountText.isEmpty
              ? Text("entry.amount.label") : Text(verbatim: draft.amountText))
              .fixedSize()
              .hidden()
              .accessibilityHidden(true)
          }
          if !draft.amountText.isEmpty {
            ViewThatFits(in: .horizontal) {
              Text(verbatim: draft.amountText)
                .fixedSize()
                .hidden()
                .frame(height: 0)
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.amount.fullValue").font(.caption).foregroundStyle(.secondary)
                Text(verbatim: draft.amountText).fixedSize(horizontal: false, vertical: true)
              }
            }
            .accessibilityHidden(true)
          }
        }
        Picker("entry.currency", selection: $draft.currency) {
          Text("VND").tag("VND")
          Text("USD").tag("USD")
        }.accessibilityIdentifier("entry.currency")
        DisclosureGroup {
          Picker("entry.format", selection: $draft.convention) {
            Text("entry.format.vi").tag(SyntheticManualEntry.Convention.vietnamese)
            Text("entry.format.en").tag(SyntheticManualEntry.Convention.english)
          }.accessibilityIdentifier("entry.format")
          Text("entry.format.help").font(.footnote).foregroundStyle(.secondary)
        } label: {
          HStack {
            Text("entry.format")
            Spacer(minLength: 8)
            Text(
              LocalizedStringKey(
                draft.convention == .vietnamese ? "entry.format.vi" : "entry.format.en")
            )
            .foregroundStyle(.primary)
          }
        }
        if let error {
          Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityIdentifier("entry.amount.error")
        }
      }
    }

    private var choicesSection: some View {
      Section {
        Menu {
          ForEach(SyntheticManualEntry.Direction.allCases, id: \.self) { value in
            Button {
              draft.selectDirection(value)
            } label: {
              Text(LocalizedStringKey("entry.direction." + value.rawValue))
            }
            .accessibilityAddTraits(draft.direction == value ? .isSelected : [])
            .accessibilityIdentifier("entry.direction.choice.\(value.rawValue)")
          }
        } label: {
          choiceLabel("entry.direction", value: "entry.direction." + draft.direction.rawValue)
        }
        .tint(.primary)
        .accessibilityIdentifier("entry.direction")
        .accessibilityValue(
          Text(
            draft.directionConfirmed
              ? "entry.status.selected"
              : (draft.direction == .unresolved
                ? "entry.status.unreviewed" : "entry.status.suggested")))

        Menu {
          ForEach(SyntheticManualEntry.Meaning.allCases, id: \.self) { value in
            Button {
              draft.selectMeaning(value)
            } label: {
              Text(LocalizedStringKey("entry.meaning." + value.rawValue))
            }
            .accessibilityAddTraits(draft.meaning == value ? .isSelected : [])
            .accessibilityIdentifier("entry.meaning.choice.\(value.rawValue)")
          }
        } label: {
          choiceLabel("entry.meaning", value: "entry.meaning." + draft.meaning.rawValue)
        }
        .tint(.primary)
        .accessibilityIdentifier("entry.meaning")
        .accessibilityValue(
          Text(
            draft.meaningConfirmed
              ? "entry.status.selected"
              : (draft.meaning == .unresolved
                ? "entry.status.unreviewed" : "entry.status.suggested")))
      }
    }

    private func choiceLabel(_ title: LocalizedStringKey, value: String) -> some View {
      ViewThatFits(in: .horizontal) {
        HStack {
          Text(title).foregroundStyle(.primary)
          Spacer(minLength: 8)
          choiceValue(value)
        }
        VStack(alignment: .leading, spacing: 6) {
          Text(title).foregroundStyle(.primary)
          choiceValue(value)
        }
      }
    }

    private func choiceValue(_ value: String) -> some View {
      HStack(spacing: 6) {
        Text(LocalizedStringKey(value)).foregroundStyle(.primary)
        Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    }

    private var detailsSection: some View {
      Section {
        TextField("entry.category.placeholder", text: $draft.category)
          .accessibilityLabel(Text("entry.category.section"))
          .accessibilityIdentifier("entry.category")
        TextField("entry.note", text: $draft.note, axis: .vertical)
          .accessibilityLabel(Text("entry.note"))
          .accessibilityIdentifier("entry.note")
        Button {
          editingDate = true
        } label: {
          ViewThatFits(in: .horizontal) {
            HStack {
              Text("entry.date")
              Spacer(minLength: 8)
              dateValue
            }
            VStack(alignment: .leading, spacing: 4) {
              Text("entry.date")
              dateValue
            }
          }
          .foregroundStyle(.primary)
        }
        .accessibilityIdentifier("entry.date.edit")
        DisclosureGroup(isExpanded: $contextExpanded) {
          TextField("entry.account", text: $draft.account)
            .accessibilityLabel(Text("entry.account"))
            .accessibilityIdentifier("entry.account")
          TextField("entry.source", text: $draft.source)
            .accessibilityLabel(Text("entry.source"))
            .accessibilityIdentifier("entry.source")
          Text("entry.context.help").font(.footnote).foregroundStyle(.secondary)
          LabeledContent("entry.timezone", value: draft.timeZoneID)
        } label: {
          Text("entry.context.section")
            .accessibilityIdentifier("entry.context.disclosure")
        }
      }
    }

    private var dateValue: some View {
      Text(verbatim: draft.dateText(locale: locale))
        .foregroundStyle(.primary)
    }

    private var requiredMarkerColor: Color {
      colorScheme == .dark ? .red : Color(red: 0.7, green: 0.1, blue: 0.08)
    }

    private var draftStatusSection: some View {
      Section {
        if saved {
          Label("entry.saved", systemImage: "checkmark.circle")
            .accessibilityIdentifier("entry.saved")
        }
        if savedDraft {
          Label("entry.draft.saved", systemImage: "tray.and.arrow.down")
            .accessibilityIdentifier("entry.draft.saved")
        }
        if currentDraftID != nil {
          Text("entry.draft.editing").font(.footnote).foregroundStyle(.secondary)
        }
      }
    }

    private var actionSection: some View {
      Section {
        if previewStale {
          Label("entry.preview.stale", systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .previewStale)
        }
        if let error {
          Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .validationError)
            .accessibilityIdentifier("entry.preview.error")
        }
        if let duplicateStaleMessage {
          Label(duplicateStaleMessage, systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .duplicateStale)
            .accessibilityIdentifier("entry.duplicate.staleMessage")
        }
        if completionNeedsReview {
          Label("entry.preview.incomplete", systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .incomplete)
            .accessibilityIdentifier("entry.preview.incomplete")
        }
        Button {
          primaryAction()
        } label: {
          Text(primaryActionKey)
        }
        .accessibilityIdentifier("entry.primaryAction")
      }
      .onChange(of: error) { _, newError in
        if let newError {
          announceValidationError(
            NSLocalizedString(errorKey(newError), comment: ""), focus: .validationError)
        }
      }
      .onChange(of: completionNeedsReview) { _, needsReview in
        if needsReview {
          announceValidationError(
            NSLocalizedString("entry.preview.incomplete", comment: ""), focus: .incomplete)
        }
      }
      .onChange(of: previewStale) { _, stale in
        if stale {
          announceValidationError(
            NSLocalizedString("entry.preview.stale", comment: ""), focus: .previewStale)
        }
      }
      .onChange(of: duplicateStaleMessage) { _, message in
        if let message {
          announceValidationError(message, focus: .duplicateStale)
        }
      }
    }

    /// The filtered-to-drafts screen opened by the derived Work item.
    @ViewBuilder private var draftsOnlySection: some View {
      Section {
        Text("entry.drafts.work.summary").font(.footnote).foregroundStyle(.secondary)
      } header: {
        Text("entry.drafts.work.item")
      }
      if store.drafts.isEmpty {
        Section {
          Text("entry.drafts.empty")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("entry.drafts.empty")
        }
      } else {
        Section("entry.drafts.inbox.title") {
          ForEach(store.drafts) { record in
            Button {
              loadDraft(record)
              draftsOnly = false
            } label: {
              draftRow(record)
            }
            .accessibilityLabel(draftAccessibilityLabel(record.draft))
            .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
          }
        }
      }
      Section {
        Button("entry.drafts.new") { draftsOnly = false }
          .accessibilityIdentifier("entry.drafts.new")
      }
    }

    private func draftRow(_ record: SyntheticManualEntry.DraftRecord) -> some View {
      VStack(alignment: .leading, spacing: 2) {
        Text("entry.drafts.inbox.item")
          .foregroundStyle(.primary)
        Text(draftSummary(record.draft))
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var draftItemsSection: some View {
      Group {
        if store.hasDraftWorkItem {
          Section("entry.drafts.work.title") {
            Label {
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.drafts.work.item")
                Text("entry.drafts.work.summary").font(.footnote).foregroundStyle(.secondary)
              }
            } icon: {
              Image(systemName: "tray.full")
            }
            .accessibilityIdentifier("entry.drafts.workItem")
          }
          Section("entry.drafts.inbox.title") {
            ForEach(store.drafts) { record in
              Button {
                loadDraft(record)
              } label: {
                draftRow(record)
              }
              .accessibilityLabel(draftAccessibilityLabel(record.draft))
              .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
            }
          }
        }
      }
    }

    private var debugRecordsSection: some View {
      Group {
        #if DEBUG
          if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
            Section("entry.debug.trace") {
              let traceText = store.sourceTrace.joined(separator: "|")
              Text(traceText)
                .font(.caption2)
                .accessibilityIdentifier("entry.debug.sourceTrace")
                .accessibilityLabel(traceText)
                .accessibilityValue(traceText)
            }
          }
        #endif
        if !store.records.isEmpty {
          Section("entry.debug.records.title") {
            ForEach(store.records) { record in
              VStack(alignment: .leading, spacing: 2) {
                Text(recordDebugSummary(record))
                  .font(.footnote)
                  .accessibilityIdentifier("debug.record.\(record.id.uuidString)")
                Text(record.possibleDuplicateOf.map(\.uuidString).joined(separator: ","))
                  .font(.caption2)
                  .foregroundStyle(.secondary)
                  .accessibilityIdentifier("debug.record.links.\(record.id.uuidString)")
              }
            }
          }
        }
      }
    }

    private var primaryActionKey: LocalizedStringKey {
      draft.canCompleteTransaction ? "entry.saveTransaction" : "entry.saveDraft"
    }

    /// Applies a previewed value that the store accepted, keeping the change
    /// notification from clearing the saved state.
    private func applyAccepted(_ accepted: SyntheticManualEntry.Draft) {
      currentDraftID = nil
      suppressDraftChangeReset = draft != accepted
      draft = accepted
      savedDraft = false
      saved = true
      completionNeedsReview = false
      onDraftsChanged?()
    }

    private func dismissOverwritePreview() {
      store.cancelOverwritePreview()
    }

    private func applyDuplicateStale() {
      store.cancelOverwritePreview()
      store.cancelDuplicateReview()
      overwritePreview = nil
      duplicateState = nil
      duplicateNotice = nil
      duplicateStaleMessage = NSLocalizedString("entry.duplicate.stale", comment: "")
    }

    private func primaryAction() {
      completionNeedsReview = false
      if draft.canCompleteTransaction {
        do {
          if let dup = try store.assessManualDuplicate(
            for: draft, completingDraftID: currentDraftID)
          {
            duplicateState = dup
            selectedDuplicateCandidateID = dup.matches.count == 1 ? dup.matches.first?.id : nil
            duplicateNotice = nil
            return
          }
        } catch {
          self.error = .malformed
          return
        }
        openPreview()
      } else {
        saveDraft()
      }
    }

    private func saveDraft() {
      let record = store.saveDraft(draft, id: currentDraftID)
      currentDraftID = record.id
      error = nil
      previewStale = false
      duplicateStaleMessage = nil
      savedDraft = true
      saved = false
      onDraftsChanged?()
    }

    private func loadDraft(_ record: SyntheticManualEntry.DraftRecord) {
      loadedDraftSnapshot = record.draft
      draft = record.draft
      currentDraftID = record.id
      error = nil
      previewStale = false
      duplicateStaleMessage = nil
      saved = false
      savedDraft = false
      store.cancelPreview()
      preview = nil
    }

    private func draftSummary(_ draft: SyntheticManualEntry.Draft) -> String {
      let amount = draft.amountText.isEmpty ? "—" : "\(draft.amountText) \(draft.currency)"
      let meaning = NSLocalizedString("entry.meaning.\(draft.meaning.rawValue)", comment: "")
      return "\(amount) · \(meaning)"
    }

    private func draftAccessibilityLabel(_ draft: SyntheticManualEntry.Draft) -> String {
      let itemTitle = NSLocalizedString("entry.drafts.inbox.item", comment: "")
      let trimmedAmount = draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
      let amount =
        trimmedAmount.isEmpty
        ? NSLocalizedString("entry.value.notProvided", comment: "")
        : "\(trimmedAmount) \(draft.currency)"
      let meaning = NSLocalizedString("entry.meaning.\(draft.meaning.rawValue)", comment: "")
      return "\(itemTitle), \(amount), \(meaning)"
    }

    private func announceValidationError(_ message: String, focus: ErrorFocusField) {
      errorFocus = focus
      AccessibilityNotification.Announcement(message).post()
    }

    @ViewBuilder
    private func overwriteFields(_ d: SyntheticManualEntry.Draft, prefix: String) -> some View {
      let amount = formattedAmount(d)
      LabeledContent("entry.amount.section", value: amount)
        .accessibilityIdentifier("entry.overwrite.\(prefix).amount")
        .accessibilityValue(amount)
      LabeledContent(
        "entry.review.amountStatus",
        value: d.amountConfirmed
          ? NSLocalizedString("entry.status.selected", comment: "")
          : NSLocalizedString("entry.status.unreviewed", comment: ""))
      let dir = directionLabel(d.direction)
      LabeledContent("entry.direction", value: dir)
        .accessibilityIdentifier("entry.overwrite.\(prefix).direction")
        .accessibilityValue(dir)
      LabeledContent(
        "entry.review.directionStatus",
        value: confirmationLabel(
          confirmed: d.directionConfirmed, unresolved: d.direction == .unresolved))
      let meaning = meaningLabel(d.meaning)
      LabeledContent("entry.meaning", value: meaning)
        .accessibilityIdentifier("entry.overwrite.\(prefix).meaning")
        .accessibilityValue(meaning)
      LabeledContent(
        "entry.review.meaningStatus",
        value: confirmationLabel(
          confirmed: d.meaningConfirmed, unresolved: d.meaning == .unresolved))
      LabeledContent("entry.category.section", value: displayOptional(d.category))
        .accessibilityIdentifier("entry.overwrite.\(prefix).category")
        .accessibilityValue(accessibilityOptional(d.category))
      LabeledContent(
        "entry.review.categoryStatus",
        value: confirmationLabel(
          confirmed: d.categoryConfirmed,
          unresolved: d.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
      LabeledContent("entry.note", value: displayOptional(d.note))
        .accessibilityIdentifier("entry.overwrite.\(prefix).note")
        .accessibilityValue(accessibilityOptional(d.note))
      LabeledContent("entry.account", value: displayOptional(d.account))
        .accessibilityIdentifier("entry.overwrite.\(prefix).account")
        .accessibilityValue(accessibilityOptional(d.account))
      LabeledContent("entry.source", value: displayOptional(d.source))
        .accessibilityIdentifier("entry.overwrite.\(prefix).source")
        .accessibilityValue(accessibilityOptional(d.source))
      let date = d.dateText(locale: locale)
      LabeledContent("entry.date", value: date)
        .accessibilityIdentifier("entry.overwrite.\(prefix).date")
        .accessibilityValue(date)
      LabeledContent("entry.timezone", value: d.timeZoneID)
        .accessibilityIdentifier("entry.overwrite.\(prefix).timezone")
        .accessibilityValue(d.timeZoneID)
    }

    private func formattedAmount(_ draft: SyntheticManualEntry.Draft) -> String {
      guard let parsed = try? draft.parsed(), case .suggested(let m) = parsed.amount else {
        let t = draft.amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "—" : "\(t) \(draft.currency)"
      }
      return MinorUnitText.string(
        minorUnits: m.minorUnits, currencyCode: m.currencyCode, locale: locale)
    }

    private func directionLabel(_ direction: SyntheticManualEntry.Direction) -> String {
      switch direction {
      case .unresolved: return NSLocalizedString("entry.direction.unresolved", comment: "")
      case .inflow: return NSLocalizedString("entry.direction.inflow", comment: "")
      case .outflow: return NSLocalizedString("entry.direction.outflow", comment: "")
      }
    }

    private func meaningLabel(_ meaning: SyntheticManualEntry.Meaning) -> String {
      let key: String
      switch meaning {
      case .unresolved: key = "entry.meaning.unresolved"
      case .expense: key = "entry.meaning.expense"
      case .income: key = "entry.meaning.income"
      case .transfer: key = "entry.meaning.transfer"
      case .refund: key = "entry.meaning.refund"
      }
      return NSLocalizedString(key, comment: "")
    }

    private func confirmationLabel(confirmed: Bool, unresolved: Bool) -> String {
      if unresolved { return NSLocalizedString("entry.status.unreviewed", comment: "") }
      return confirmed
        ? NSLocalizedString("entry.status.selected", comment: "")
        : NSLocalizedString("entry.status.suggested", comment: "")
    }

    private func displayOptional(_ value: String) -> String {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? "—" : trimmed
    }

    /// Accessibility value for optional text: preserves the actual value, or a localized
    /// "Not provided" for blank values (visual display remains an em dash).
    private func accessibilityOptional(_ value: String) -> String {
      let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? NSLocalizedString("entry.value.notProvided", comment: "") : trimmed
    }

    private func candidateSummary(_ match: SyntheticManualEntry.MemoryStore.DuplicateMatch)
      -> String
    {
      let amount = MinorUnitText.string(
        minorUnits: match.value.minorUnits, currencyCode: match.value.currencyCode, locale: locale)
      let dir = directionLabel(match.draft.direction)
      let meaning = meaningLabel(match.draft.meaning)
      return "\(amount) · \(dir) / \(meaning)"
    }

    private func recordDebugSummary(_ record: SyntheticManualEntry.Record) -> String {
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

    private func candidateDetails(_ match: SyntheticManualEntry.MemoryStore.DuplicateMatch)
      -> String
    {
      var parts: [String] = [match.draft.dateText(locale: locale)]
      let note = match.draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
      if !note.isEmpty { parts.append(note) }
      let cat = match.draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
      if !cat.isEmpty { parts.append(cat) }
      return parts.joined(separator: " · ")
    }

    private func openPreview() {
      do {
        let item = try store.makePreview(draft, completingDraftID: currentDraftID)
        error = nil
        previewStale = false
        completionNeedsReview = false
        duplicateStaleMessage = nil
        preview = item
      } catch SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction {
        // The completion gate and preview validation must agree; surface the
        // review state rather than silently saving a draft under a completion action.
        completionNeedsReview = true
      } catch let validation as AmountInput.ValidationError {
        error = validation
      } catch {
        self.error = .malformed
      }
    }

    /// True while the form still holds exactly the draft that was just loaded, so the
    /// field onChange handlers do not mistake the load for a user edit.
    private var isRestoringLoadedDraft: Bool {
      guard let loadedDraftSnapshot else { return false }
      return draft == loadedDraftSnapshot
    }

    private func resetAmount() {
      draft.refreshAmount()
      error = nil
    }

    private func errorKey(_ error: AmountInput.ValidationError) -> String {
      switch error {
      case .unsupportedCurrency: "entry.error.currency"
      case .malformed: "entry.error.malformed"
      case .signNotAllowed: "entry.error.sign"
      case .excessivePrecision: "entry.error.precision"
      case .overflow: "entry.error.overflow"
      }
    }

  }

  private struct SyntheticEntryPreview: View {
    enum Status { case confirmed, needsReview, onAcceptance, none }
    let draft: SyntheticManualEntry.Draft
    let accept: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
      NavigationStack {
        GeometryReader { geometry in
          Form {
            Section {
              if geometry.size.width < 360 || dynamicTypeSize.isAccessibilitySize {
                Text("entry.preview.title")
                  .font(.headline)
                  .accessibilityAddTraits(.isHeader)
                  .accessibilityIdentifier("entry.preview.heading")
              }
              Text("entry.preview.disclaimer").font(.subheadline)
              Text("entry.preview.shortReview").font(.footnote)
              reviewRow(
                "entry.amount.section",
                value: Text(verbatim: "\(draft.amountText) \(draft.currency)"),
                status: draft.amountConfirmed ? .confirmed : .onAcceptance,
                id: "entry.review.amount")
              reviewRow(
                "entry.direction",
                value: Text(LocalizedStringKey("entry.direction." + draft.direction.rawValue)),
                status: draft.directionConfirmed
                  ? .confirmed : (draft.direction == .unresolved ? .needsReview : .onAcceptance),
                id: "entry.review.direction")
              reviewRow(
                "entry.meaning",
                value: Text(LocalizedStringKey("entry.meaning." + draft.meaning.rawValue)),
                status: draft.meaningConfirmed
                  ? .confirmed : (draft.meaning == .unresolved ? .needsReview : .onAcceptance),
                id: "entry.review.meaning")
              reviewRow(
                "entry.category.section",
                value: !draft.hasCategory
                  ? Text("entry.category.uncategorized") : Text(verbatim: draft.category),
                status: !draft.hasCategory
                  ? .none : (draft.categoryConfirmed ? .confirmed : .onAcceptance),
                id: "entry.review.category")
              if !draft.note.isEmpty {
                LabeledContent("entry.note", value: draft.note)
              }
              if let parsed = try? draft.parsed(), case .suggested(let amount) = parsed.amount,
                amount.minorUnits == 0
              {
                Text("entry.zero.unresolved").font(.footnote).foregroundStyle(.secondary)
              }
            }
            Section {
              LabeledContent("entry.date") {
                Text(verbatim: draft.dateText(locale: locale)).foregroundStyle(.primary)
              }
              LabeledContent("entry.timezone") {
                Text(verbatim: draft.timeZoneID).foregroundStyle(.primary)
              }
              if !draft.account.isEmpty { LabeledContent("entry.account", value: draft.account) }
              if !draft.source.isEmpty { LabeledContent("entry.source", value: draft.source) }
            }
          }
        }
        .navigationTitle("entry.preview.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("entry.toolbar.edit") { dismiss() }
              .accessibilityLabel(Text("entry.back"))
              .accessibilityIdentifier("entry.back")
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("entry.toolbar.accept", action: accept)
              .fontWeight(.semibold)
              .accessibilityLabel(Text("entry.save.synthetic"))
              .accessibilityIdentifier("entry.save")
          }
        }
        .accessibilityIdentifier("entry.preview.screen")
      }
    }

    private func reviewRow(_ title: LocalizedStringKey, value: Text, status: Status, id: String)
      -> some View
    {
      LabeledContent {
        VStack(alignment: .trailing, spacing: 2) {
          HStack {
            value.fixedSize(horizontal: false, vertical: true)
          }
        }
        .foregroundStyle(.primary)
      } label: {
        Text(title)
      }
      .accessibilityElement(children: .combine)
      .accessibilityValue(Text(statusKey(status)))
      .accessibilityIdentifier(id)
    }

    private func statusKey(_ status: Status) -> LocalizedStringKey {
      switch status {
      case .confirmed: "entry.status.selected"
      case .needsReview: "entry.status.unreviewed"
      case .onAcceptance: "entry.status.onAcceptance"
      case .none: "entry.status.noCategory"
      }
    }
  }

  /// Keeps one editable field alive when switching between inline and stacked layouts.
  private struct AmountRowLayout: Layout {
    let stack: Bool
    private let spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let width =
        proposal.width
        ?? (subviews[0].sizeThatFits(.unspecified).width
          + spacing + subviews[2].sizeThatFits(.unspecified).width)
      let label = subviews[0].sizeThatFits(.unspecified)
      let stacked =
        stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > width
      let fieldWidth = stacked ? width : max(0, width - label.width - spacing)
      let field = subviews[1].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
      return CGSize(
        width: width,
        height: stacked ? label.height + spacing + field.height : max(label.height, field.height))
    }

    func placeSubviews(
      in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
      let label = subviews[0].sizeThatFits(.unspecified)
      let stacked =
        stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > bounds.width
      let fieldWidth = stacked ? bounds.width : max(0, bounds.width - label.width - spacing)
      subviews[0].place(
        at: CGPoint(x: bounds.minX, y: stacked ? bounds.minY : bounds.midY),
        anchor: stacked ? .topLeading : .leading, proposal: .unspecified)
      subviews[1].place(
        at: CGPoint(
          x: stacked ? bounds.minX : bounds.minX + label.width + spacing,
          y: stacked ? bounds.minY + label.height + spacing : bounds.midY),
        anchor: stacked ? .topLeading : .leading,
        proposal: ProposedViewSize(width: fieldWidth, height: nil))
    }
  }

#endif
