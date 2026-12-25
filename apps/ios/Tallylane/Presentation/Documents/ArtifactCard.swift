import SwiftUI
import TallylanePrototype

struct ArtifactCard: View {
  let document: PersonalDocument
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(alignment: .top, spacing: 12) {
        RoundedRectangle(cornerRadius: 10)
          .fill(PrototypeTheme.raised)
          .frame(width: 52, height: 64)
          .overlay {
            Image(systemName: document.kind.symbol)
              .foregroundStyle(PrototypeTheme.secondaryText)
          }
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(document.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .lineLimit(2)
          Text(LocalizedStringKey(document.kind.titleKey))
            .font(.caption)
            .foregroundStyle(PrototypeTheme.secondaryText)
          Text(document.updatedAt, format: .dateTime.day().month().year())
            .font(.caption)
            .foregroundStyle(PrototypeTheme.secondaryText)
        }
        Spacer(minLength: 0)
        Text("artifact.open")
          .font(.caption.weight(.semibold))
      }
      .padding(12)
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("artifact.card.\(document.id)")
  }
}
