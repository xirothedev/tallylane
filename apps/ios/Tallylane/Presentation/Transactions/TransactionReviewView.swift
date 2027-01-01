import SwiftUI

/// Synced rows that still need the owner to say what they were.
///
/// Nothing is preselected or guessed.
struct TransactionReviewView: View {
  let model: SepayAccountModel
  @Environment(\.locale) private var locale
  @State private var editMode = EditMode.inactive
  @State private var selected: Set<UUID> = []

  private var isBusy: Bool { model.isSaving || model.isLoading }

  var body: some View {
    List(selection: $selected) {
      if let error = model.reviewError ?? model.lastError, error != .notConfigured {
        ServerErrorBanner(title: LocalizedStringKey(error.messageKey))
      }
      if editMode.isEditing {
        section(model.pendingReview.filter(isSelectable))
        // A flagged row or money coming in needs its own decision.
        section(model.pendingReview.filter { !isSelectable($0) }, header: "review.individual")
      } else {
        section(model.pendingReview)
      }
    }
    .overlay {
      if model.pendingReview.isEmpty {
        ContentUnavailableView("review.empty", systemImage: "checkmark.circle")
      }
    }
    .groupedListStyle()
    .modifier(CompactDockClearance())
    .environment(\.editMode, $editMode)
    .onAppear { model.clearReviewError() }
    .navigationTitle("review.title")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if !model.pendingReview.isEmpty {
        ToolbarItem(placement: .primaryAction) {
          Button(editMode.isEditing ? "review.done" : "review.select") {
            selected = []
            editMode = editMode.isEditing ? .inactive : .active
          }
          .accessibilityIdentifier("review.select")
        }
      }
    }
    .safeAreaInset(edge: .bottom) {
      if editMode.isEditing { batchActions }
    }
  }

  @ViewBuilder private func section(
    _ transactions: [SepayTransaction], header: LocalizedStringKey? = nil
  ) -> some View {
    if !transactions.isEmpty {
      Section {
        ForEach(transactions) { row($0) }
      } header: {
        if let header { Text(header) }
      } footer: {
        if header == nil { Text("review.footer") }
      }
    }
  }

  private var batchActions: some View {
    VStack(spacing: Metrics.gap) {
      Button {
        apply(.expense)
      } label: {
        Text("review.markExpense \(selected.count)").frame(maxWidth: .infinity, minHeight: 32)
      }
      .primaryActionStyle()
      .accessibilityIdentifier("review.markExpense")
      Button {
        apply(.internalTransfer)
      } label: {
        Text("review.markTransfer \(selected.count)").frame(maxWidth: .infinity, minHeight: 32)
      }
      .buttonStyle(.bordered)
    }
    .disabled(selected.isEmpty || isBusy)
    .padding(Metrics.margin)
    .background(.bar)
    .modifier(CompactDockClearance())
  }

  private func row(_ transaction: SepayTransaction) -> some View {
    VStack(alignment: .leading, spacing: Metrics.gapTight) {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.gapRow) {
          title(transaction)
          Spacer(minLength: 0)
          amount(transaction)
        }
        VStack(alignment: .leading, spacing: Metrics.gapTight) {
          title(transaction)
          amount(transaction)
        }
      }
      if transaction.possibleDuplicate {
        Label("transactions.possibleDuplicate", systemImage: "exclamationmark.triangle")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(PrototypeTheme.warning)
      }
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Metrics.gapRow) {
          date(transaction)
          Spacer(minLength: 0)
          decisionMenu(transaction)
        }
        VStack(alignment: .leading, spacing: Metrics.gapTight) {
          date(transaction)
          decisionMenu(transaction)
        }
      }
    }
    .selectionDisabled(!isSelectable(transaction))
    .swipeActions(edge: .trailing, allowsFullSwipe: false) { swipeActions(transaction) }
  }

  private func title(_ transaction: SepayTransaction) -> some View {
    Text(verbatim: transaction.displayTitle).font(.subheadline.weight(.semibold))
  }

  private func amount(_ transaction: SepayTransaction) -> some View {
    Text(verbatim: transaction.displayAmount(locale: locale))
      .font(.subheadline.weight(.medium))
      .monospacedDigit()
  }

  private func date(_ transaction: SepayTransaction) -> some View {
    Text(verbatim: transaction.rowDate(locale: locale))
      .font(.footnote)
      .foregroundStyle(PrototypeTheme.secondaryText)
  }

  @ViewBuilder private func decisionMenu(_ transaction: SepayTransaction) -> some View {
    if !editMode.isEditing || !isSelectable(transaction) {
      Menu {
        ForEach(transaction.allowedDecisions, id: \.self) { decision in
          Button(LocalizedStringKey(decision.titleKey)) {
            Task { await model.decide(decision, for: [transaction.id]) }
          }
        }
      } label: {
        HStack(spacing: Metrics.gapTight) {
          Text("review.choose")
          Image(systemName: "chevron.up.chevron.down")
            .font(.caption2.weight(.semibold))
            .accessibilityHidden(true)
        }
        .font(.subheadline.weight(.medium))
        .frame(minHeight: Metrics.rowMin)
        .contentShape(Rectangle())
      }
      .disabled(isBusy)
      .accessibilityIdentifier("review.choose.\(transaction.id)")
    }
  }

  /// The two answers that cover most money going out.
  @ViewBuilder private func swipeActions(_ transaction: SepayTransaction) -> some View {
    if !isBusy, isSelectable(transaction) {
      Button(LocalizedStringKey(SepayDecision.expense.titleKey)) {
        Task { await model.decide(.expense, for: [transaction.id]) }
      }
      .tint(PrototypeTheme.accent)
      Button("review.swipe.transfer") {
        Task { await model.decide(.internalTransfer, for: [transaction.id]) }
      }
      .tint(.gray)
    }
  }

  private func isSelectable(_ transaction: SepayTransaction) -> Bool {
    !transaction.possibleDuplicate && transaction.direction == .outgoing
  }

  private func apply(_ decision: SepayDecision) {
    let ids = Array(selected)
    Task {
      let saved = await model.decide(decision, for: ids)
      // Rows saved before a failure are no longer waiting, so they cannot stay selected.
      selected.formIntersection(model.pendingReview.map(\.id))
      if saved { editMode = .inactive }
    }
  }
}
