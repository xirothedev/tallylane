#if DEBUG
import SwiftUI

/// Available only through an explicit DEBUG launch argument; the store is in-memory.
struct SyntheticManualEntryView: View {
  @Environment(\.locale) private var locale
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var draft = SyntheticManualEntry.Draft()
  @State private var store = SyntheticManualEntry.MemoryStore()
  @State private var preview: SyntheticManualEntry.Preview?
  @State private var error: AmountInput.ValidationError?
  @State private var previewStale = false
  @State private var finished = false
  @State private var saved = false
  @State private var savedDraft = false
  @State private var editingDate = false
  @State private var currentDraftID: UUID?
  @State private var suppressDraftChangeReset = false
  @FocusState private var amountFocused: Bool

  var body: some View {
    if finished {
      AppShell()
    } else {
      NavigationStack {
        Form {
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
        }
        .navigationTitle("entry.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("action.cancel") { finished = true }
              .accessibilityIdentifier("entry.cancel")
          }
        }
        .onChange(of: draft.amountText) { _, _ in resetAmount() }
        .onChange(of: draft.currency) { _, _ in resetAmount() }
        .onChange(of: draft.convention) { _, _ in resetAmount() }
        .onChange(of: draft.category) { _, _ in draft.categoryConfirmed = false }
        .onChange(of: draft) { _, _ in
          if suppressDraftChangeReset {
            suppressDraftChangeReset = false
          } else {
            saved = false
            savedDraft = false
          }
          if preview != nil {
            store.cancelPreview()
            preview = nil
            previewStale = true
          }
        }
        .sheet(item: $preview, onDismiss: { store.cancelPreview() }) { item in
          SyntheticEntryPreview(draft: item.draft) {
            do {
              let accepted = try store.accept(item, currentDraft: draft, completingDraftID: currentDraftID)
              preview = nil
              currentDraftID = nil
              suppressDraftChangeReset = true
              draft = accepted
              savedDraft = false
              saved = true
            } catch SyntheticManualEntry.MemoryStore.PreviewError.stale {
              preview = nil
              previewStale = true
            } catch SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction {
              preview = nil
              error = .malformed
            } catch {
              preview = nil
              self.error = (error as? AmountInput.ValidationError) ?? .malformed
            }
          }
        }
        .sheet(isPresented: $editingDate) {
          NavigationStack {
            Form {
              DatePicker("entry.date", selection: $draft.date, displayedComponents: [.date, .hourAndMinute])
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
          .accessibilityHidden(true)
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
          (draft.amountText.isEmpty ? Text("entry.amount.label") : Text(verbatim: draft.amountText))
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
          Text(LocalizedStringKey(draft.convention == .vietnamese ? "entry.format.vi" : "entry.format.en"))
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
          }.accessibilityIdentifier("entry.direction.choice.\(value.rawValue)")
        }
      } label: {
        choiceLabel("entry.direction", value: "entry.direction." + draft.direction.rawValue)
      }
      .tint(.primary)
      .accessibilityIdentifier("entry.direction")
      .accessibilityValue(Text(draft.directionConfirmed ? "entry.status.selected" :
        (draft.direction == .unresolved ? "entry.status.unreviewed" : "entry.status.suggested")))

      Menu {
        ForEach(SyntheticManualEntry.Meaning.allCases, id: \.self) { value in
          Button {
            draft.selectMeaning(value)
          } label: {
            Text(LocalizedStringKey("entry.meaning." + value.rawValue))
          }.accessibilityIdentifier("entry.meaning.choice.\(value.rawValue)")
        }
      } label: {
        choiceLabel("entry.meaning", value: "entry.meaning." + draft.meaning.rawValue)
      }
      .tint(.primary)
      .accessibilityIdentifier("entry.meaning")
      .accessibilityValue(Text(draft.meaningConfirmed ? "entry.status.selected" :
        (draft.meaning == .unresolved ? "entry.status.unreviewed" : "entry.status.suggested")))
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
      Button { editingDate = true } label: {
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
      DisclosureGroup("entry.context.section") {
        TextField("entry.account", text: $draft.account)
          .accessibilityIdentifier("entry.account")
        TextField("entry.source", text: $draft.source)
          .accessibilityIdentifier("entry.source")
        Text("entry.context.help").font(.footnote).foregroundStyle(.secondary)
        LabeledContent("entry.timezone", value: draft.timeZoneID)
      }
    }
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
      }
      if let error {
        Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
          .foregroundStyle(.red)
          .accessibilityIdentifier("entry.preview.error")
      }
      Button {
        primaryAction()
      } label: {
        Text(primaryActionKey)
      }
      .accessibilityIdentifier("entry.primaryAction")
    }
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
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.drafts.inbox.item")
                  .foregroundStyle(.primary)
                Text(draftSummary(record.draft))
                  .font(.footnote)
                  .foregroundStyle(.secondary)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
          }
        }
      }
    }
  }

  private var primaryActionKey: LocalizedStringKey {
    draft.canCompleteTransaction ? "entry.saveTransaction" : "entry.saveDraft"
  }

  private func primaryAction() {
    if draft.canCompleteTransaction {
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
    savedDraft = true
    saved = false
  }

  private func loadDraft(_ record: SyntheticManualEntry.DraftRecord) {
    draft = record.draft
    currentDraftID = record.id
    error = nil
    previewStale = false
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

  private var dateValue: some View {
    Text(verbatim: draft.dateText(locale: locale))
      .foregroundStyle(.primary)
  }

  private var requiredMarkerColor: Color {
    colorScheme == .dark ? .red : Color(red: 0.7, green: 0.1, blue: 0.08)
  }

  private func openPreview() {
    do {
      let item = try store.makePreview(draft)
      error = nil
      previewStale = false
      preview = item
    } catch SyntheticManualEntry.MemoryStore.PreviewError.incompleteForTransaction {
      // Keep draft-save path available; do not claim a completed transaction.
      error = nil
      previewStale = false
      saveDraft()
    } catch let validation as AmountInput.ValidationError {
      error = validation
    } catch {
      self.error = .malformed
    }
  }

  private func resetAmount() { draft.refreshAmount(); error = nil }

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
            reviewRow("entry.amount.section", value: Text(verbatim: "\(draft.amountText) \(draft.currency)"),
                      status: draft.amountConfirmed ? .confirmed : .onAcceptance, id: "entry.review.amount")
            reviewRow("entry.direction",
                      value: Text(LocalizedStringKey("entry.direction." + draft.direction.rawValue)),
                      status: draft.directionConfirmed ? .confirmed :
                        (draft.direction == .unresolved ? .needsReview : .onAcceptance), id: "entry.review.direction")
            reviewRow("entry.meaning",
                      value: Text(LocalizedStringKey("entry.meaning." + draft.meaning.rawValue)),
                      status: draft.meaningConfirmed ? .confirmed :
                        (draft.meaning == .unresolved ? .needsReview : .onAcceptance), id: "entry.review.meaning")
            reviewRow("entry.category.section",
                      value: !draft.hasCategory ? Text("entry.category.uncategorized") : Text(verbatim: draft.category),
                      status: !draft.hasCategory ? .none : (draft.categoryConfirmed ? .confirmed : .onAcceptance),
                      id: "entry.review.category")
            if !draft.note.isEmpty {
              LabeledContent("entry.note", value: draft.note)
            }
            if let parsed = try? draft.parsed(), case .suggested(let amount) = parsed.amount, amount.minorUnits == 0 {
              Text("entry.zero.unresolved").font(.footnote).foregroundStyle(.secondary)
            }
          }
          Section {
            LabeledContent("entry.date") {
              Text(verbatim: draft.dateText(locale: locale)).foregroundStyle(.primary)
            }
            LabeledContent("entry.timezone") { Text(verbatim: draft.timeZoneID).foregroundStyle(.primary) }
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

  private func reviewRow(_ title: LocalizedStringKey, value: Text, status: Status, id: String) -> some View {
    LabeledContent {
      VStack(alignment: .trailing, spacing: 2) {
        HStack {
          value.fixedSize(horizontal: false, vertical: true)
        }
      }
      .foregroundStyle(.primary)
    } label: { Text(title) }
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
    let width = proposal.width ?? (subviews[0].sizeThatFits(.unspecified).width
                                    + spacing + subviews[2].sizeThatFits(.unspecified).width)
    let label = subviews[0].sizeThatFits(.unspecified)
    let stacked = stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > width
    let fieldWidth = stacked ? width : max(0, width - label.width - spacing)
    let field = subviews[1].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
    return CGSize(width: width, height: stacked ? label.height + spacing + field.height : max(label.height, field.height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let label = subviews[0].sizeThatFits(.unspecified)
    let stacked = stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > bounds.width
    let fieldWidth = stacked ? bounds.width : max(0, bounds.width - label.width - spacing)
    subviews[0].place(at: CGPoint(x: bounds.minX, y: stacked ? bounds.minY : bounds.midY),
                      anchor: stacked ? .topLeading : .leading, proposal: .unspecified)
    subviews[1].place(at: CGPoint(x: stacked ? bounds.minX : bounds.minX + label.width + spacing,
                                  y: stacked ? bounds.minY + label.height + spacing : bounds.midY),
                      anchor: stacked ? .topLeading : .leading,
                      proposal: ProposedViewSize(width: fieldWidth, height: nil))
  }
}

#endif
