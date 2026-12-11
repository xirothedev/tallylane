import SwiftUI

struct PropertyChip: View {
  let symbol: String
  let title: LocalizedStringKey

  var body: some View {
    Label(title, systemImage: symbol)
      .font(.subheadline.weight(.medium))
      .labelStyle(.titleAndIcon)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .background(PrototypeTheme.surface, in: Capsule())
      .accessibilityElement(children: .combine)
  }
}

struct PropertyChipGroup<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    ChipWrap { content }
      .padding(8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }
}

struct DetailTitle: View {
  let title: LocalizedStringKey

  var body: some View {
    Text(title)
      .font(.title.weight(.bold))
      .foregroundStyle(.primary)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.isHeader)
  }
}

struct DetailActionBar<Content: View>: View {
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @ViewBuilder var content: Content

  var body: some View {
    HStack(spacing: 12) {
      content
      Spacer(minLength: 0)
    }
    .font(.body.weight(.medium))
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, minHeight: 52)
    .background(.bar, in: Capsule())
    .overlay(Capsule().stroke(PrototypeTheme.separator))
    .padding(.horizontal, 16)
    .padding(.bottom, horizontalSizeClass == .compact ? 84 : 8)
  }
}

struct DetailSectionTitle: View {
  let title: LocalizedStringKey

  var body: some View {
    Text(title)
      .font(.title3.weight(.semibold))
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.top, 12)
      .accessibilityAddTraits(.isHeader)
  }
}

private struct ChipWrap: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 320
    let rows = rows(in: width, subviews: subviews)
    let height = rows.reduce(CGFloat.zero) { partial, row in
      partial + (row.map(\.height).max() ?? 0) + spacing
    }
    return CGSize(width: width, height: max(0, height - spacing))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var y = bounds.minY
    for row in rows(in: bounds.width, subviews: subviews) {
      var x = bounds.minX
      let rowHeight = row.map(\.height).max() ?? 0
      for item in row {
        item.view.place(
          at: CGPoint(x: x, y: y),
          proposal: ProposedViewSize(width: item.width, height: item.height))
        x += item.width + spacing
      }
      y += rowHeight + spacing
    }
  }

  private func rows(in width: CGFloat, subviews: Subviews) -> [[(
    view: LayoutSubview, width: CGFloat, height: CGFloat
  )]] {
    var rows: [[(view: LayoutSubview, width: CGFloat, height: CGFloat)]] = [[]]
    var used: CGFloat = 0
    for view in subviews {
      let ideal = view.sizeThatFits(.unspecified)
      let itemWidth = min(ideal.width, width)
      let size = view.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil))
      if used > 0, used + spacing + itemWidth > width {
        rows.append([])
        used = 0
      }
      rows[rows.count - 1].append((view, itemWidth, size.height))
      used += (used == 0 ? 0 : spacing) + itemWidth
    }
    return rows.filter { !$0.isEmpty }
  }
}
