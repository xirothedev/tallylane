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
  var showsDisclosure = false
  @ScaledMetric(relativeTo: .body) private var symbolSize: CGFloat = 32
  @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 17
  @ViewBuilder var content: Content

  var body: some View {
    HStack(spacing: 12) {
      leadingMark
      content.frame(maxWidth: .infinity, alignment: .leading)
      if showsDisclosure {
        PrototypeDisclosureIndicator()
      }
    }
    .frame(minHeight: 52)
    .padding(.vertical, 6)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  private var leadingMark: some View {
    let side = min(symbolSize, 44)
    let glyph = min(glyphSize, side * 0.56)
    return PrototypeGlyph(symbol: symbol, weight: .bold)
      .frame(width: glyph, height: glyph)
      .foregroundStyle(symbolColor)
      .frame(width: side, height: side)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(PrototypeTheme.separator, lineWidth: 1)
      }
      .overlay(alignment: .bottomTrailing) {
        if let taskBadge {
          PrototypeGlyph(
            symbol: taskBadge.symbol,
            weight: taskBadge == .completed ? .fill : .bold
          )
          .frame(width: 10, height: 10)
          .foregroundStyle(PrototypeTheme.accent)
          .padding(2)
          .background(PrototypeTheme.surface, in: Circle())
          .offset(x: 1, y: 1)
        }
      }
      .accessibilityHidden(true)
  }
}

struct CompactRowText: ViewModifier {
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  var lines = 1

  func body(content: Content) -> some View {
    content.lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : lines)
      .truncationMode(.tail)
  }
}

struct CollectionRowStyle: ViewModifier {
  var selected = false

  func body(content: Content) -> some View {
    content
      .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
      .listRowSeparator(.visible)
      .listRowSeparatorTint(PrototypeTheme.separator)
      .alignmentGuide(.listRowSeparatorLeading) { dimensions in
        dimensions[.leading] + 44
      }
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
  var showsDisclosure = false

  var body: some View {
    CompactRow(
      symbol: item.status.symbol,
      symbolColor: item.status == .approvedDemo
        ? PrototypeTheme.accent : PrototypeTheme.secondaryText,
      showsDisclosure: showsDisclosure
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

struct CitationList: View {
  let sourceIDs: [String]
  let contextID: String
  @Environment(PrototypeStore.self) private var store
  @State private var expanded = false

  var body: some View {
    DisclosureGroup(isExpanded: $expanded) {
      if sourceIDs.isEmpty {
        Text("citations.none")
          .font(.subheadline)
          .foregroundStyle(PrototypeTheme.secondaryText)
      }
      ForEach(sourceIDs, id: \.self) { id in
        if let source = store.source(id) {
          SourceDetailButton(source: source, formSizing: true) {
            HStack(spacing: 8) {
              Label {
                Text(LocalizedStringKey(source.titleKey))
              } icon: {
                PrototypeGlyph(symbol: "doc.text")
                  .frame(width: 16, height: 16)
              }
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              .multilineTextAlignment(.leading)
              PrototypeDisclosureIndicator()
            }
          }
          .accessibilityIdentifier("source.\(contextID).\(id)")
        } else {
          Text("citations.unavailable")
        }
      }
    } label: {
      Label {
        Text("citations.title")
      } icon: {
        PrototypeGlyph(symbol: "link")
          .frame(width: 16, height: 16)
      }
      .font(.subheadline.weight(.semibold))
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .contentShape(Rectangle())
      .accessibilityIdentifier("citations.\(contextID)")
    }
    .padding(.horizontal, 14)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 14))
  }
}

struct SourceDetailButton<Content: View>: View {
  let source: PrototypeSource
  var formSizing = false
  @ViewBuilder var label: Content
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showingSource = false
  @Namespace private var transition

  var body: some View {
    Button {
      showingSource = true
    } label: {
      label
        .contentShape(Rectangle())
        .matchedTransitionSource(id: source.id, in: transition) { source in
          source.clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
    .buttonStyle(.plain)
    .sheet(isPresented: $showingSource) {
      if width == .compact {
        let detail =
          modalDetail
          .presentationDetents([.large])
          .presentationDragIndicator(.visible)
        if reduceMotion {
          detail
        } else {
          detail.navigationTransition(.zoom(sourceID: source.id, in: transition))
        }
      } else if formSizing {
        modalDetail
          .presentationSizing(.form)
          .presentationDragIndicator(.visible)
      } else {
        modalDetail.presentationDragIndicator(.visible)
      }
    }
  }
  private var modalDetail: some View {
    NavigationStack { SourceDetailView(source: source) }
  }
}

struct SourceDetailView: View {
  @Environment(\.locale) private var locale
  let source: PrototypeSource
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    let memo = locale.appString(String.LocalizationValue(source.noteKey))
    let labels = source.labels(in: memo)
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        Text(LocalizedStringKey(source.titleKey))
          .font(.title2.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("source.detail.title.\(source.id)")
        VStack(alignment: .leading, spacing: 4) {
          Text("source.amount")
            .font(.caption.weight(.medium))
            .foregroundStyle(PrototypeTheme.secondaryText)
          Text(-source.amountVND, format: .currency(code: "VND").precision(.fractionLength(0)))
            .font(.title.weight(.semibold))
            .monospacedDigit()
            .accessibilityIdentifier("source.amount")
          Text("entry.direction.outflow")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(PrototypeTheme.secondaryText)
            .accessibilityIdentifier("source.direction")
        }
        VStack(alignment: .leading, spacing: 10) {
          LabeledContent("source.date") {
            Text(source.date, format: .dateTime.day().month(.wide).year())
          }
          LabeledContent("source.import") {
            Text(LocalizedStringKey(source.importSourceKey))
          }
          .accessibilityIdentifier("source.import")
          if let account = source.accountKey {
            LabeledContent("source.account") { Text(LocalizedStringKey(account)) }
          }
          LabeledContent("source.category") {
            Text(LocalizedStringKey(source.categoryKey ?? "entry.category.uncategorized"))
          }
          .accessibilityIdentifier("source.category")
        }
        .font(.subheadline)
        .padding(14)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 12))
        VStack(alignment: .leading, spacing: 6) {
          Text("source.memo").font(.subheadline.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
          Text(verbatim: memo).foregroundStyle(PrototypeTheme.secondaryText)
        }
        if !labels.isEmpty {
          LabeledContent("source.labels") {
            Text(verbatim: labels.joined(separator: " · "))
          }
          .font(.subheadline)
          .accessibilityIdentifier("source.labels")
        }
      }
      .padding(24)
      .frame(maxWidth: 620, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
    .background(PrototypeTheme.canvas)
    .environment(\.timeZone, TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt)
    .navigationTitle("source.detail")
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("source.detail")
    .accessibilityAction(.escape) { dismiss() }
    .modifier(CompactDockClearance())
  }
}

private struct OpenSecondaryDestinationKey: EnvironmentKey {
  static let defaultValue: (String) -> Void = { _ in }
}

extension EnvironmentValues {
  var openSecondaryDestination: (String) -> Void {
    get { self[OpenSecondaryDestinationKey.self] }
    set { self[OpenSecondaryDestinationKey.self] = newValue }
  }
}

struct MainPageStyle: ViewModifier {
  let title: LocalizedStringKey
  @Environment(PrototypeStore.self) private var store
  @Environment(\.prototypeWide) private var wide
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.openSecondaryDestination) private var openSecondaryDestination

  func body(content: Content) -> some View {
    content
      .modifier(CompactDockClearance())
      .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
      .navigationTitle(title)
      .toolbarTitleDisplayMode(.inlineLarge)
      .toolbar {
        if width == .regular || store.showsDebugMenu {
          ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 12) {
              if width == .regular {
                Menu {
                  Button {
                    openSecondaryDestination("transactions")
                  } label: {
                    Label(
                      "navigation.transactions", systemImage: AppDestination.transactions.symbol)
                  }
                  .accessibilityIdentifier("menu.transactions")
                  Button {
                    openSecondaryDestination("sync")
                  } label: {
                    Label("navigation.sync", systemImage: AppDestination.sync.symbol)
                  }
                  .accessibilityIdentifier("menu.sync")
                  Button {
                    openSecondaryDestination("settings")
                  } label: {
                    Label("navigation.settings", systemImage: AppDestination.settings.symbol)
                  }
                  .accessibilityIdentifier("menu.settings")
                } label: {
                  Image(systemName: "line.3.horizontal")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityLabel(Text("navigation.more"))
                }
                .accessibilityIdentifier("navigation.more")
              }
              PrototypeMenu()
            }
          }
        }
      }
  }
}
