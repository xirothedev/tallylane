import PhosphorSwift
import SwiftUI

enum PrototypeGlyphWeight {
  case regular, bold, fill
}

/// Product icons come from Phosphor.
///
/// Close, back, keyboard, and menu checks stay on SF Symbols so those controls
/// keep the platform affordance.
struct PrototypeGlyph: View {
  let symbol: String
  var weight: PrototypeGlyphWeight = .regular

  var body: some View {
    if let icon = Self.icons[symbol] {
      image(for: icon)
        .renderingMode(.template)
        .resizable()
        .scaledToFit()
    } else {
      Image(systemName: symbol)
        .resizable()
        .scaledToFit()
    }
  }

  private func image(for icon: Ph) -> Image {
    let resolved =
      weight == .regular && symbol.hasSuffix(".fill") ? PrototypeGlyphWeight.fill : weight
    switch resolved {
    case .regular: return icon.regular
    case .bold: return icon.bold
    case .fill: return icon.fill
    }
  }

  private static let icons: [String: Ph] = [
    "checklist": .listChecks,
    "tray": .tray,
    "tray.full": .tray,
    "tray.and.arrow.down": .trayArrowDown,
    "ellipsis.bubble": .chatCircle,
    "bubble.left": .chatCircle,
    "magnifyingglass": .magnifyingGlass,
    "list.bullet.rectangle": .receipt,
    "doc.on.doc": .files,
    "document.on.document": .copy,
    "xmark": .x,
    "doc.text": .fileText,
    "doc.badge.clock": .fileDashed,
    "doc.badge.plus": .filePlus,
    "doc.badge.minus": .fileMinus,
    "arrow.trianglehead.clockwise": .arrowsClockwise,
    "arrow.triangle.2.circlepath": .arrowsClockwise,
    "gearshape": .gear,
    "bolt": .lightning,
    "bolt.circle": .lightning,
    "bolt.badge.clock": .lightning,
    "chart.line.uptrend.xyaxis": .chartLineUp,
    "exclamationmark.circle": .warningCircle,
    "exclamationmark.triangle": .warning,
    "checkmark.seal": .sealCheck,
    "checkmark.circle": .checkCircle,
    "checkmark.circle.fill": .checkCircle,
    "checkmark": .check,
    "pencil.circle": .pencilCircle,
    "pencil": .pencil,
    "circle.dashed": .circleDashed,
    "circle.dotted": .circleDashed,
    "pause.circle": .pauseCircle,
    "sparkle": .sparkle,
    "sparkles": .sparkle,
    "circle": .circle,
    "circle.lefthalf.filled": .circleHalf,
    "arrow.up.right": .arrowUpRight,
    "arrow.down.left": .arrowDownLeft,
    "person.crop.circle": .userCircle,
    "person": .user,
    "bell": .bell,
    "globe": .globe,
    "accessibility": .personArmsSpread,
    "square.stack": .stack,
    "cloud": .cloud,
    "hand.raised": .handPalm,
    "hand.thumbsup": .thumbsUp,
    "hand.thumbsup.fill": .thumbsUp,
    "hand.thumbsdown": .thumbsDown,
    "hand.thumbsdown.fill": .thumbsDown,
    "text.bubble": .chatText,
    "folder": .folder,
    "folder.badge.plus": .folderPlus,
    "shippingbox": .package,
    "archivebox": .archive,
    "chart.bar": .chartBar,
    "calendar": .calendar,
    "flag": .flag,
    "tag": .tag,
    "square.and.pencil": .notePencil,
    "photo": .image,
    "chevron.forward": .caretRight,
    "plus": .plus,
    "link": .link,
    "paperclip": .paperclip,
    "trash": .trash,
    "house": .house,
    "graduationcap": .graduationCap,
    "drop": .drop,
    "car": .car,
    "flask": .flask,
    "wifi.slash": .wifiSlash,
    "line.3.horizontal.decrease": .funnel,
    "sidebar.right": .sidebarSimple,
  ]
}

struct PrototypeDisclosureIndicator: View {
  var body: some View {
    PrototypeGlyph(symbol: "chevron.forward", weight: .bold)
      .frame(width: 15, height: 15)
      .foregroundStyle(Color.primary.opacity(0.62))
      .accessibilityHidden(true)
  }
}
