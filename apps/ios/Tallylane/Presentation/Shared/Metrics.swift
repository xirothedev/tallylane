import SwiftUI

/// Sizes and gaps shared by every screen.
///
/// Round controls use `Circle` or `Capsule` instead of a radius.
enum Metrics {
  /// Page edge and card padding.
  static let margin: CGFloat = 16
  /// Content inside a grouped list's card, as the system insets it.
  static let groupedInset: CGFloat = 20
  /// Title to subtitle.
  static let gapTight: CGFloat = 4
  /// Related controls.
  static let gap: CGFloat = 8
  /// Icon to text, and text to amount.
  static let gapRow: CGFloat = 12
  /// Blocks in a detail page.
  static let gapSection: CGFloat = 20
  /// Row content; with `rowPadding` above and below, a one or two line row is 60 points.
  static let rowMin: CGFloat = 44
  static let rowPadding: CGFloat = 8
  static let radiusTile: CGFloat = 8
  static let radiusCard: CGFloat = 16
  static let radiusPanel: CGFloat = 24
  /// The square behind a row's glyph.
  static let tile: CGFloat = 32
  /// The tile stops growing here at large text sizes.
  static let tileMax: CGFloat = 44
  static let tileGlyph: CGFloat = 18
  static let inlineGlyph: CGFloat = 16
  static let dockGlyph: CGFloat = 22
}

private struct FeedListStyle: ViewModifier {
  func body(content: Content) -> some View {
    content
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .navigationLinkIndicatorVisibility(.hidden)
  }
}

private struct GroupedListStyle: ViewModifier {
  @Environment(\.prototypeWide) private var wide

  func body(content: Content) -> some View {
    content
      .listStyle(.insetGrouped)
      .scrollContentBackground(.hidden)
      .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
  }
}

/// Lets `CompactRow` set the row height inside a grouped list.
///
/// The side insets match the system rows of the same card, so their edges line up.
struct GroupedRowInsets: ViewModifier {
  func body(content: Content) -> some View {
    content.listRowInsets(
      EdgeInsets(
        top: 0, leading: Metrics.groupedInset, bottom: 0, trailing: Metrics.groupedInset))
  }
}

extension View {
  /// Long lists people scan: Transactions, Inbox, Work, and Search.
  func feedListStyle() -> some View { modifier(FeedListStyle()) }

  /// Everything else: figures, settings, forms, and details.
  func groupedListStyle() -> some View { modifier(GroupedListStyle()) }

  /// The page inset for a scrolling detail screen.
  func detailPagePadding() -> some View {
    padding(.horizontal, Metrics.margin).padding(.vertical, Metrics.gapSection)
  }
}
