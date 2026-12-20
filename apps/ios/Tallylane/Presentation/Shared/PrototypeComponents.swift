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
  static let success = Color("BrandMint")
  static let sidebarIcon = Color("AccentColor")
  static let sidebarSelection = Color("SidebarSelection")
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
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
          .overlay(RoundedRectangle(cornerRadius: 14).stroke(PrototypeTheme.separator))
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
  var taskBadge: PrototypeTaskBadge?
  @ScaledMetric(relativeTo: .body) private var symbolSize: CGFloat = 26
  @ViewBuilder var content: Content

  var body: some View {
    HStack(spacing: 11) {
      leadingMark
      content.frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(minHeight: 48)
    .padding(.vertical, 5)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private var leadingMark: some View {
    Image(systemName: symbol)
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(symbolColor)
      .frame(width: min(symbolSize, 46), height: min(symbolSize, 46))
      .overlay(alignment: .bottomTrailing) {
        if let taskBadge {
          Image(systemName: taskBadge.symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(PrototypeTheme.accent)
            .padding(3)
            .background(PrototypeTheme.surface, in: Circle())
        }
      }
      .accessibilityHidden(true)
  }
}

struct CompactRowText: ViewModifier {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  func body(content: Content) -> some View {
    content.lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      .truncationMode(.tail)
  }
}

struct CollectionRowStyle: ViewModifier {
  var selected = false

  func body(content: Content) -> some View {
    content
      .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
      .listRowSeparator(.hidden)
      .listRowBackground(
        Color.clear.overlay {
          if selected {
            RoundedRectangle(cornerRadius: 12)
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

  var body: some View {
    CompactRow(
      symbol: item.status.symbol,
      symbolColor: item.status == .approvedDemo ? PrototypeTheme.accent : .secondary
    ) {
      VStack(alignment: .leading, spacing: 3) {
        WorkItemTitle(item: item)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
          .modifier(CompactRowText())
        if !summaryText.isEmpty {
          Text(verbatim: summaryText)
            .font(.caption)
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
