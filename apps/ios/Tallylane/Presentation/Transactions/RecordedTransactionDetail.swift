#if DEBUG
  import SwiftUI

  struct RecordedTransactionDetail: View {
    @Environment(LocalDiagnostics.self) private var diagnostics
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    private let store: SyntheticManualEntry.MemoryStore?
    private let onChange: (() -> Void)?
    @State private var record: SyntheticManualEntry.Record
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var failed = false

    init(
      record: SyntheticManualEntry.Record, store: SyntheticManualEntry.MemoryStore? = nil,
      onChange: (() -> Void)? = nil
    ) {
      self.store = store
      self.onChange = onChange
      _record = State(initialValue: record)
    }

    var body: some View {
      NavigationStack {
        List {
          Section {
            Text(verbatim: record.signedAmount(locale: locale))
              .font(.title.weight(.semibold))
              .monospacedDigit()
            LabeledContent("entry.date", value: record.draft.dateText(locale: locale))
            LabeledContent("entry.direction") {
              Text(LocalizedStringKey("entry.direction." + record.draft.direction.rawValue))
            }
            .accessibilityIdentifier("transactions.recorded.direction")
            LabeledContent("entry.meaning") {
              Text(LocalizedStringKey("entry.meaning." + record.draft.meaning.rawValue))
            }
            .accessibilityIdentifier("transactions.recorded.meaning")
            LabeledContent("source.category") {
              if let category = record.value.category {
                Text(verbatim: category)
              } else {
                Text("entry.category.uncategorized")
              }
            }
            if let source = record.value.sourceID {
              LabeledContent("source.import", value: source)
            }
            if let account = record.value.accountID {
              LabeledContent("source.account", value: account)
            }
          }
          if !record.draft.note.isEmpty {
            Section("entry.note") {
              Text(verbatim: record.draft.note).textSelection(.enabled)
            }
          }
          if !record.revisions.isEmpty {
            Section("transaction.history") {
              ForEach(record.revisions.indices.reversed(), id: \.self) { index in
                let revision = record.revisions[index]
                DisclosureGroup {
                  revisionFields(revision.beforeDraft)
                } label: {
                  Text(revision.time, format: .dateTime.day().month().hour().minute())
                }
                .accessibilityIdentifier("transactions.recorded.revision")
              }
            }
          }
        }
        .navigationTitle("transactions.recorded.detail")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityAction(.escape) { dismiss() }
        .toolbar {
          if store != nil {
            ToolbarItem(placement: .primaryAction) {
              Menu {
                Button("transaction.edit", systemImage: "pencil") { editing = true }
                  .accessibilityIdentifier("transactions.recorded.edit")
                Button("transaction.delete", systemImage: "trash", role: .destructive) {
                  confirmingDelete = true
                }
                .accessibilityIdentifier("transactions.recorded.delete")
              } label: {
                Label("navigation.more", systemImage: "ellipsis").labelStyle(.iconOnly)
              }
              .accessibilityIdentifier("transactions.recorded.actions")
            }
          }
        }
        .confirmationDialog(
          "transaction.delete.confirm", isPresented: $confirmingDelete,
          titleVisibility: .visible
        ) {
          Button("transaction.delete", role: .destructive, action: removeRecord)
            .accessibilityIdentifier("transactions.recorded.delete.confirm")
          Button("action.cancel", role: .cancel) {}
        } message: {
          Text("transaction.delete.notice")
        }
        .sheet(isPresented: $editing) {
          if let store {
            SyntheticManualEntryView(
              store: store, record: record,
              onTransactionSaved: {
                if let changed = store.records.first(where: { $0.id == record.id }) {
                  record = changed
                }
                onChange?()
              },
              onFinish: { editing = false })
          }
        }
        .alert("transaction.storage.error", isPresented: $failed) {
          Button("action.done", role: .cancel) {}
        }
      }
    }

    private func removeRecord() {
      guard let store else { return }
      do {
        try store.deleteRecord(record)
        diagnostics.record(.transactionDeleted)
        onChange?()
        dismiss()
      } catch {
        failed = true
        diagnostics.record(.transactionStorageFailed)
      }
    }

    @ViewBuilder private func revisionFields(_ draft: SyntheticManualEntry.Draft) -> some View {
      LabeledContent("entry.amount.section", value: "\(draft.amountText) \(draft.currency)")
      LabeledContent("entry.direction") {
        Text(LocalizedStringKey("entry.direction." + draft.direction.rawValue))
      }
      LabeledContent("entry.meaning") {
        Text(LocalizedStringKey("entry.meaning." + draft.meaning.rawValue))
      }
      LabeledContent("entry.date", value: draft.dateText(locale: locale))
      if !draft.category.isEmpty { LabeledContent("source.category", value: draft.category) }
      if !draft.source.isEmpty { LabeledContent("source.import", value: draft.source) }
      if !draft.account.isEmpty { LabeledContent("source.account", value: draft.account) }
      if !draft.note.isEmpty { LabeledContent("entry.note", value: draft.note) }
    }
  }

#endif
