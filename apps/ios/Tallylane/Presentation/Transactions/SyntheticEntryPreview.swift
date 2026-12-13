#if DEBUG
  import SwiftUI

  struct SyntheticEntryPreview: View {
    enum Status { case confirmed, needsReview, onAcceptance, none }
    let draft: SyntheticManualEntry.Draft
    var durable = false
    var isCorrection = false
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
              if !durable { Text("entry.preview.disclaimer").font(.subheadline) }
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
            Button(isCorrection || durable ? "action.save" : "entry.toolbar.accept", action: accept)
              .fontWeight(.semibold)
              .accessibilityLabel(
                Text(isCorrection || durable ? "action.save" : "entry.save.synthetic")
              )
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
#endif
