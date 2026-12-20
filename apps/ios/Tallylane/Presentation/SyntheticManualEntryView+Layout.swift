#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension View {
    /// On wide layouts, keep the editable fields out of sight while reviewing the same values.
    @ViewBuilder func entryPreview<Review: View>(
      item: Binding<SyntheticManualEntry.Preview?>, fullScreen: Bool,
      onDismiss: @escaping () -> Void,
      @ViewBuilder content: @escaping (SyntheticManualEntry.Preview) -> Review
    ) -> some View {
      if fullScreen {
        fullScreenCover(item: item, onDismiss: onDismiss, content: content)
      } else {
        sheet(item: item, onDismiss: onDismiss, content: content)
      }
    }
  }

  struct AmountRowLayout: Layout {
    let stack: Bool
    let spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let width =
        proposal.width
        ?? (subviews[0].sizeThatFits(.unspecified).width
          + spacing + subviews[2].sizeThatFits(.unspecified).width)
      let label = subviews[0].sizeThatFits(.unspecified)
      let stacked =
        stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > width
      let fieldWidth = stacked ? width : max(0, width - label.width - spacing)
      let field = subviews[1].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
      return CGSize(
        width: width,
        height: stacked ? label.height + spacing + field.height : max(label.height, field.height))
    }

    func placeSubviews(
      in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
      let label = subviews[0].sizeThatFits(.unspecified)
      let stacked =
        stack || label.width + spacing + subviews[2].sizeThatFits(.unspecified).width > bounds.width
      let fieldWidth = stacked ? bounds.width : max(0, bounds.width - label.width - spacing)
      subviews[0].place(
        at: CGPoint(x: bounds.minX, y: stacked ? bounds.minY : bounds.midY),
        anchor: stacked ? .topLeading : .leading, proposal: .unspecified)
      subviews[1].place(
        at: CGPoint(
          x: stacked ? bounds.minX : bounds.minX + label.width + spacing,
          y: stacked ? bounds.minY + label.height + spacing : bounds.midY),
        anchor: stacked ? .topLeading : .leading,
        proposal: ProposedViewSize(width: fieldWidth, height: nil))
    }
  }

#endif
