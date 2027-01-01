import Accessibility
import SwiftUI
import TallylanePrototype

enum PrototypeTheme {
  static let canvas = Color("Canvas")
  static let surface = Color("Surface")
  static let raised = Color("RaisedSurface")
  static let page = Color("PageSurface")
  static let section = Color("SectionSurface")
  static let secondaryText = Color("SecondaryText")
  static let separator = Color("Separator")
  static let accent = Color.accentColor
  /// Text on an accent fill: white on the light theme's blue, black on the dark theme's pale blue.
  static let onAccent = Color(uiColor: .systemBackground)
  static let success = Color("BrandMint")
  /// Text that needs attention; unlike the system orange it stays readable at small sizes.
  static let warning = Color("Warning")
  static let sidebarIcon = Color("AccentColor")
  static let sidebarSelection = Color("SidebarSelection")
}

/// The filled button of a screen's main action.
private struct PrimaryActionStyle: ViewModifier {
  @Environment(\.isEnabled) private var isEnabled

  func body(content: Content) -> some View {
    content
      .buttonStyle(.borderedProminent)
      .foregroundStyle(isEnabled ? PrototypeTheme.onAccent : PrototypeTheme.secondaryText)
  }
}

extension View {
  func primaryActionStyle() -> some View { modifier(PrimaryActionStyle()) }
}

private struct PrototypeWideKey: EnvironmentKey {
  static let defaultValue = false
}
extension EnvironmentValues {
  var prototypeWide: Bool {
    get { self[PrototypeWideKey.self] }
    set { self[PrototypeWideKey.self] = newValue }
  }
}

struct FeedbackBanner: View {
  @Environment(\.locale) private var locale
  @Environment(PrototypeStore.self) private var store

  private var chatFeedback: String? {
    store.feedbackKey.flatMap { $0.hasPrefix("chat.") ? $0 : nil }
  }

  var body: some View {
    Group {
      if let feedback = chatFeedback {
        Text(LocalizedStringKey(feedback))
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.primary)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
          .overlay(
            RoundedRectangle(cornerRadius: Metrics.radiusCard).stroke(PrototypeTheme.separator)
          )
          .padding(.horizontal, 16)
          .padding(.top, 8)
          .accessibilityIdentifier("prototype.feedback")
          .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .onChange(of: chatFeedback) { _, newKey in
      guard let newKey else { return }
      announceActionFeedback(newKey, locale: locale)
    }
  }
}

func announceActionFeedback(_ key: String, locale: Locale) {
  AccessibilityNotification.Announcement(
    locale.appString(String.LocalizationValue(key))
  ).post()
}

struct PrototypeMenu: View {
  @Environment(PrototypeStore.self) private var store

  var body: some View {
    if store.showsDebugMenu {
      Menu {
        Section("demo.data") {
          ForEach(PrototypeScenario.allCases, id: \.self) { scenario in
            Button {
              store.load(scenario)
            } label: {
              Label(
                LocalizedStringKey(scenario.titleKey),
                systemImage: store.scenario == scenario ? "checkmark" : "circle")
            }
            .accessibilityAddTraits(store.scenario == scenario ? .isSelected : [])
            .accessibilityIdentifier("demo.\(scenario.rawValue)")
          }
        }
        Section("demo.appearance") {
          ForEach(PrototypeAppearance.allCases, id: \.self) { appearance in
            Button {
              store.appearance = appearance
            } label: {
              Label(
                LocalizedStringKey(appearance.titleKey),
                systemImage: store.appearance == appearance ? "checkmark" : "circle")
            }
            .accessibilityAddTraits(store.appearance == appearance ? .isSelected : [])
            .accessibilityIdentifier("appearance.\(appearance.rawValue)")
          }
        }
      } label: {
        Image(systemName: "ellipsis")
          .font(.system(size: 16, weight: .semibold))
          .accessibilityLabel(Text("demo.menu"))
      }
      .accessibilityIdentifier("prototype.menu")
    }
  }
}

struct PrototypeStateView: View {
  let scope: String
  @Environment(PrototypeStore.self) private var store

  var body: some View {
    let titleKey = "\(scope).empty.title"
    let messageKey = "\(scope).empty.message"
    if store.scenario == .failure {
      ContentUnavailableView {
        Label("demo.error.title", systemImage: "exclamationmark.triangle")
      } description: {
        Text("demo.error.body")
      } actions: {
        Button("action.retry") { store.load(.samples) }
          .accessibilityIdentifier("demo.retry")
      }
      .accessibilityIdentifier("prototype.error")
    } else {
      ContentUnavailableView(
        LocalizedStringKey(titleKey),
        systemImage: scope == "work" ? "checklist" : "tray",
        description: Text(LocalizedStringKey(messageKey))
      )
      .accessibilityIdentifier("\(scope).empty")
    }
  }
}

struct WorkItemTitle: View {
  let item: PrototypeWorkItem
  var body: some View {
    if let title = item.customTitle {
      Text(verbatim: title)
    } else {
      Text(LocalizedStringKey(item.titleKey))
    }
  }
}

struct StatusBadge: View {
  let status: PrototypeStatus
  var body: some View {
    Label(LocalizedStringKey(status.titleKey), systemImage: status.symbol)
      .font(.caption.weight(.medium))
      .foregroundStyle(
        status == .approvedDemo ? PrototypeTheme.accent : PrototypeTheme.secondaryText
      )
      .fixedSize(horizontal: false, vertical: true)
  }
}

// The row owns visual alignment. Each list supplies the text and its accessibility state.
struct CompactRow<Content: View>: View {
  let symbol: String
  let symbolColor: Color
  var showsDisclosure = false
  @ScaledMetric(relativeTo: .body) private var symbolSize = Metrics.tile
  @ScaledMetric(relativeTo: .body) private var glyphSize = Metrics.tileGlyph
  @ViewBuilder var content: Content

  var body: some View {
    HStack(spacing: Metrics.gapRow) {
      leadingMark
      content.frame(maxWidth: .infinity, alignment: .leading)
      if showsDisclosure {
        PrototypeDisclosureIndicator()
      }
    }
    .frame(minHeight: Metrics.rowMin)
    .padding(.vertical, Metrics.rowPadding)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private var leadingMark: some View {
    let side = min(symbolSize, Metrics.tileMax)
    let glyph = min(glyphSize, side * 0.56)
    return PrototypeGlyph(symbol: symbol, weight: .bold)
      .frame(width: glyph, height: glyph)
      .foregroundStyle(symbolColor)
      .frame(width: side, height: side)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusTile))
      .overlay {
        RoundedRectangle(cornerRadius: Metrics.radiusTile)
          .strokeBorder(PrototypeTheme.separator, lineWidth: 1)
      }
      .accessibilityHidden(true)
  }
}

struct CompactRowText: ViewModifier {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  var lines = 1
  /// Nil shows the whole text at accessibility sizes.
  var accessibilityLines: Int?

  func body(content: Content) -> some View {
    content.lineLimit(dynamicTypeSize.isAccessibilitySize ? accessibilityLines : lines)
      .truncationMode(.tail)
  }
}

struct CollectionRowStyle: ViewModifier {
  var selected = false
  @ScaledMetric(relativeTo: .body) private var symbolSize = Metrics.tile

  func body(content: Content) -> some View {
    // Start the separator under the text, however large the tile has grown.
    let textStart = min(symbolSize, Metrics.tileMax) + Metrics.gapRow
    content
      .listRowInsets(
        EdgeInsets(top: 0, leading: Metrics.margin, bottom: 0, trailing: Metrics.margin)
      )
      .listRowSeparator(.visible)
      .listRowSeparatorTint(PrototypeTheme.separator)
      .alignmentGuide(.listRowSeparatorLeading) { dimensions in
        dimensions[.leading] + textStart
      }
      .listRowBackground(
        Color.clear.overlay {
          if selected {
            RoundedRectangle(cornerRadius: Metrics.radiusTile)
              .fill(PrototypeTheme.accent.opacity(0.12))
              .padding(.horizontal, 8)
          }
        }
      )
  }
}

struct CollectionSectionTitle: View {
  let title: LocalizedStringKey

  var body: some View {
    Text(title)
      .font(.footnote.weight(.semibold))
      .foregroundStyle(PrototypeTheme.secondaryText)
      .textCase(nil)
      .padding(.top, 8)
      .accessibilityAddTraits(.isHeader)
  }
}

struct WorkRow: View {
  @Environment(\.locale) private var locale
  let item: PrototypeWorkItem
  var showsDisclosure = false

  var body: some View {
    CompactRow(
      symbol: item.status.symbol,
      symbolColor: item.status == .approvedDemo
        ? PrototypeTheme.accent : PrototypeTheme.secondaryText,
      showsDisclosure: showsDisclosure
    ) {
      VStack(alignment: .leading, spacing: Metrics.gapTight) {
        WorkItemTitle(item: item)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
          .modifier(CompactRowText())
        if !summaryText.isEmpty {
          Text(verbatim: summaryText)
            .font(.footnote)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .modifier(CompactRowText())
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
  }

  private var accessibilityLabel: Text {
    let title =
      item.customTitle.map { Text(verbatim: $0) } ?? Text(LocalizedStringKey(item.titleKey))
    let summary = Text(verbatim: summaryText)
    let status = Text(LocalizedStringKey(item.status.titleKey))
    if summaryText.isEmpty { return Text("\(title), \(status)") }
    // Some summaries already state the status; don't announce it twice.
    let statusText = locale.appString(String.LocalizationValue(item.status.titleKey))
    if summaryText.localizedCaseInsensitiveContains(statusText) {
      return Text("\(title), \(summary)")
    }
    return Text("\(title), \(summary), \(status)")
  }

  private var summaryText: String {
    item.customSummary
      ?? (item.summaryKey.isEmpty
        ? "" : locale.appString(String.LocalizationValue(item.summaryKey)))
  }
}
