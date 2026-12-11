import SwiftUI
import TallylanePrototype

struct TransactionsView: View {
  @Environment(PrototypeStore.self) private var store
  @State private var selectedSource: PrototypeSource?

  var body: some View {
    List(store.sources) { source in
      Button {
        selectedSource = source
      } label: {
        CompactRow(symbol: "banknote", symbolColor: .secondary) {
          VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(source.titleKey))
              .font(.body.weight(.semibold))
            Text(source.amountVND, format: .currency(code: "VND").precision(.fractionLength(0)))
              .font(.subheadline.weight(.medium))
              .foregroundStyle(PrototypeTheme.secondaryText)
              .monospacedDigit()
          }
        }
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("transactions.row.\(source.id)")
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .accessibilityIdentifier("transactions.content")
    .modifier(MainPageStyle(title: "navigation.transactions"))
    .sheet(item: $selectedSource) { source in
      SourceDetailView(source: source)
    }
  }
}
