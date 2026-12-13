import SwiftUI

struct DetailHeading<Heading: View, Actions: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ViewBuilder var heading: Heading
  @ViewBuilder var actions: Actions

  var body: some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    layout {
      heading
        .font(.title2.weight(.semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
      HStack(spacing: 0) { actions }
        .fixedSize()
        .modifier(GlassControlSurface(shape: Capsule(), interactive: !reduceMotion))
    }
  }
}
