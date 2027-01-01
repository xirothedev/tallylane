import SwiftUI
import TallylanePrototype

/// What an Automation produced.
///
/// Results that need no decision stay here instead of in Inbox.
struct AutomationHistory: View {
  let automationID: String
  @Environment(PrototypeStore.self) private var store

  var body: some View {
    let results = store.results(forAutomation: automationID)
    if !results.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Text("automation.history")
          .font(.subheadline.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
        ForEach(results) { result in
          NavigationLink(value: PrototypeRoute.inbox(result.id)) {
            CompactRow(
              symbol: result.kind.symbol, symbolColor: PrototypeTheme.secondaryText,
              showsDisclosure: true
            ) {
              VStack(alignment: .leading, spacing: Metrics.gapTight) {
                Text(LocalizedStringKey(result.titleKey))
                  .font(.subheadline.weight(.semibold))
                  .modifier(CompactRowText(lines: 2))
                if let publishedAt = result.publishedAt {
                  Text(publishedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .font(.footnote)
                    .foregroundStyle(PrototypeTheme.secondaryText)
                }
              }
            }
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("automation.result.\(result.id)")
        }
      }
    }
  }
}
