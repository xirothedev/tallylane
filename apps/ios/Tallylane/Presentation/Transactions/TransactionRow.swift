import SwiftUI

/// One transaction, drawn the same way in Transactions and on Overview.
struct TransactionRow: View {
  let title: Text
  let date: Text
  let amount: Text
  /// Nil when the source did not say which way the money went.
  var inflow: Bool? = false
  var showsDisclosure = false
  var possibleDuplicate = false
  var status: String?
  /// Replaces the direction arrow.
  var symbol: String?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var directionSymbol: String {
    inflow.map { $0 ? "arrow.down.left" : "arrow.up.right" } ?? "questionmark.circle"
  }

  var body: some View {
    CompactRow(
      symbol: symbol ?? directionSymbol,
      symbolColor: inflow == true ? PrototypeTheme.success : PrototypeTheme.secondaryText,
      showsDisclosure: showsDisclosure
    ) {
      let layout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.gapTight))
        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Metrics.gapRow))
      layout {
        VStack(alignment: .leading, spacing: Metrics.gapTight) {
          title
            .font(.subheadline.weight(.semibold))
            .modifier(CompactRowText(lines: 2))
          date
            .font(.footnote)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .modifier(CompactRowText())
          if let status {
            Text(LocalizedStringKey(status))
              .font(.footnote)
              .foregroundStyle(PrototypeTheme.secondaryText)
              .modifier(CompactRowText())
          }
          if possibleDuplicate {
            Label("transactions.possibleDuplicate", systemImage: "exclamationmark.triangle")
              .font(.footnote.weight(.semibold))
              .foregroundStyle(PrototypeTheme.warning)
              .modifier(CompactRowText())
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        amount
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.primary)
          .monospacedDigit()
          .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
          .layoutPriority(1)
      }
    }
  }
}
