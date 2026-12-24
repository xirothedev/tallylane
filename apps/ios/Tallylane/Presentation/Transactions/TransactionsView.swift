import SwiftUI
import TallylanePrototype

struct TransactionsView: View {
  @Environment(PrototypeStore.self) private var store
  #if DEBUG
    var recorded: [SyntheticManualEntry.Record] = []
    var drafts: [SyntheticManualEntry.DraftRecord] = []
    var editorStore: SyntheticManualEntry.MemoryStore?
    var onOpenDraft: ((UUID) -> Void)?
    var onChange: (() -> Void)?
    @State private var selectedRecordID: UUID?
  #endif

  var body: some View {
    List {
      #if DEBUG
        if editorStore?.unavailable == true {
          Label("ledger.unavailable", systemImage: "exclamationmark.triangle")
            .foregroundStyle(.secondary)
        }
        if !drafts.isEmpty, let onOpenDraft {
          Section {
            ForEach(drafts) { entry in
              Button {
                onOpenDraft(entry.id)
              } label: {
                CompactRow(
                  symbol: "doc.badge.clock", symbolColor: PrototypeTheme.accent,
                  showsDisclosure: true
                ) {
                  VStack(alignment: .leading, spacing: 3) {
                    Text("entry.drafts.inbox.item").font(.subheadline.weight(.semibold))
                    Text(
                      verbatim: entry.draft.note.isEmpty ? entry.draft.amountText : entry.draft.note
                    )
                    .font(.caption).foregroundStyle(PrototypeTheme.secondaryText)
                    .modifier(CompactRowText())
                  }
                }
              }
              .buttonStyle(.plain)
              .modifier(CollectionRowStyle())
              .accessibilityIdentifier("transactions.draft.\(entry.id)")
            }
          } header: {
            CollectionSectionTitle(title: "entry.drafts.inbox.title")
          }
        }
        if !recorded.isEmpty {
          Section {
            ForEach(recorded) { record in
              Button {
                selectedRecordID = record.id
              } label: {
                RecordedTransactionRow(record: record, showsDisclosure: true)
              }
              .buttonStyle(.plain)
              .modifier(CollectionRowStyle())
              .accessibilityIdentifier("transactions.recorded.\(record.id)")
            }
          } header: {
            CollectionSectionTitle(title: "transactions.recorded")
          }
        }
      #endif
      ForEach(store.sources) { source in
        NavigationLink {
          SourceDetailView(source: source)
        } label: {
          TransactionRow(
            title: Text(LocalizedStringKey(source.titleKey)),
            date: Text(source.date, format: .dateTime.day().month(.abbreviated)),
            amount: Text(
              -source.amountVND, format: .currency(code: "VND").precision(.fractionLength(0))),
            showsDisclosure: true)
        }
        .modifier(CollectionRowStyle())
        .accessibilityIdentifier("transactions.row.\(source.id)")
      }
    }
    .environment(\.timeZone, TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt)
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .navigationLinkIndicatorVisibility(.hidden)
    .accessibilityIdentifier("transactions.content")
    .modifier(MainPageStyle(title: "navigation.transactions"))
    #if DEBUG
      .navigationDestination(item: $selectedRecordID) { id in
        if let record = recorded.first(where: { $0.id == id }) {
          RecordedTransactionDetail(record: record, store: editorStore, onChange: onChange)
        }
      }
    #endif
  }
}

private struct TransactionRow: View {
  let title: Text
  let date: Text
  let amount: Text
  var inflow = false
  var showsDisclosure = false
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    CompactRow(
      symbol: inflow ? "arrow.down.left" : "arrow.up.right",
      symbolColor: inflow ? PrototypeTheme.success : PrototypeTheme.secondaryText,
      showsDisclosure: showsDisclosure
    ) {
      let layout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
      layout {
        VStack(alignment: .leading, spacing: 3) {
          title
            .font(.subheadline.weight(.semibold))
            .modifier(CompactRowText(lines: 2))
          date
            .font(.caption)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .modifier(CompactRowText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        amount
          .font(.subheadline.weight(.medium))
          .monospacedDigit()
          .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
          .layoutPriority(1)
      }
    }
  }
}

#if DEBUG
  private struct RecordedTransactionRow: View {
    let record: SyntheticManualEntry.Record
    var showsDisclosure = false
    @Environment(\.locale) private var locale

    var body: some View {
      TransactionRow(
        title: Text(verbatim: record.displayTitle),
        date: Text(verbatim: record.draft.dateText(locale: locale)),
        amount: Text(verbatim: record.signedAmount(locale: locale)),
        inflow: record.value.direction == .inflow,
        showsDisclosure: showsDisclosure)
    }
  }

  extension SyntheticManualEntry.Record {
    var displayTitle: String {
      if !draft.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return draft.note }
      return String(
        localized: String.LocalizationValue("entry.direction." + draft.direction.rawValue))
    }

    func signedAmount(locale: Locale) -> String {
      let signed = value.direction == .outflow ? -value.minorUnits : value.minorUnits
      return MinorUnitText.string(
        minorUnits: signed, currencyCode: value.currencyCode, locale: locale)
    }
  }
#endif
