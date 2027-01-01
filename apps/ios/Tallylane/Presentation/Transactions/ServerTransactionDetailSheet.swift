import SwiftUI

struct ServerTransactionDetailSheet: View {
  let transaction: SepayTransaction
  let model: SepayAccountModel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale

  private var canonical: SepayTransaction? {
    guard let id = transaction.possibleDuplicateOfId else { return nil }
    return model.transactions.first { $0.id == id }
  }

  /// The row as last saved; the sheet was opened with an earlier copy.
  private var current: SepayTransaction {
    model.transactions.first { $0.id == transaction.id } ?? transaction
  }

  @ViewBuilder private var decisionSection: some View {
    if !current.allowedDecisions.isEmpty {
      Section {
        Picker(
          "review.question",
          selection: Binding(
            get: { current.decision },
            set: { value in Task { await model.decide(value, for: [transaction.id]) } })
        ) {
          Text("review.unconfirmed").tag(SepayDecision?.none)
          ForEach(current.allowedDecisions, id: \.self) { decision in
            Text(LocalizedStringKey(decision.titleKey)).tag(SepayDecision?.some(decision))
          }
        }
        .pickerStyle(.inline)
        .labelsHidden()
        .disabled(model.isSaving || model.isLoading)
      } header: {
        Text("review.question")
      }
      if let error = model.reviewError ?? model.lastError, error != .notConfigured {
        ServerErrorBanner(title: LocalizedStringKey(error.messageKey))
      }
    }
  }

  var body: some View {
    NavigationStack {
      List {
        decisionSection
        if transaction.possibleDuplicate {
          Section {
            Label("transactions.possibleDuplicate", systemImage: "exclamationmark.triangle")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(PrototypeTheme.warning)
            Text("transactions.detail.reviewBody")
              .font(.footnote)
              .foregroundStyle(PrototypeTheme.secondaryText)
            if let id = transaction.possibleDuplicateOfId {
              LabeledContent("transactions.detail.canonical") {
                Text(verbatim: canonical?.displayTitle ?? id.uuidString)
                  .multilineTextAlignment(.trailing)
              }
              .accessibilityIdentifier("transactions.detail.canonical")
            }
          } header: {
            Text("transactions.detail.reviewTitle")
          }
        }

        Section {
          Text(verbatim: transaction.displayTitle)
            .font(.headline)
          LabeledContent("transactions.detail.amount") {
            Text(verbatim: transaction.displayAmount(locale: locale))
              .font(.body.weight(.semibold))
              .monospacedDigit()
          }
          LabeledContent("transactions.detail.source") {
            Text(verbatim: transaction.sourceLabel)
          }
          if let bank = transaction.bankCode {
            LabeledContent("transactions.detail.bank") {
              Text(verbatim: bank)
            }
          }
          if let account = transaction.accountNumber {
            LabeledContent("transactions.detail.account") {
              Text(verbatim: account)
            }
          }
          if let reference = transaction.referenceCode {
            LabeledContent("transactions.detail.reference") {
              Text(verbatim: reference)
            }
          }
          do {
            let time = transaction.displayDate(locale: locale)
            LabeledContent("transactions.detail.time") {
              Text(verbatim: time)
            }
          }
        } header: {
          Text("transactions.detail.title")
        }
      }
      .groupedListStyle()
      .onAppear { model.clearReviewError() }
      .navigationTitle("transactions.detail.title")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close") { dismiss() }
        }
      }
    }
  }
}
