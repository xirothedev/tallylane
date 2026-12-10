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
  @Environment(PrototypeStore.self) private var store

  var body: some View {
    Group {
      if let feedback = store.feedbackKey {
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
    .onChange(of: store.feedbackKey) { _, newKey in
      guard let newKey else { return }
      AccessibilityNotification.Announcement(
        Bundle.main.localizedString(forKey: newKey, value: nil, table: nil)
      ).post()
    }
  }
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
        Label("demo.menu", systemImage: "ellipsis.circle")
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

// Shared geometry for compact Work and Inbox rows; the caller owns semantics.
struct CompactRow<Content: View>: View {
  let symbol: String
  let symbolColor: Color
  var unread = false
  var taskBadge: PrototypeTaskBadge?
  var badgeBackground = PrototypeTheme.surface
  @ScaledMetric(relativeTo: .body) private var symbolSize: CGFloat = 38
  @ScaledMetric(relativeTo: .body) private var badgeSize: CGFloat = 18
  @ScaledMetric(relativeTo: .body) private var unreadSize: CGFloat = 8
  @ScaledMetric(relativeTo: .body) private var badgeOffset: CGFloat = 4
  @ViewBuilder var content: Content

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      Image(systemName: symbol)
        .font(.body.weight(.medium))
        .foregroundStyle(symbolColor)
        .frame(width: symbolSize, height: symbolSize)
        .background(PrototypeTheme.raised, in: Circle())
        .overlay(alignment: .topTrailing) {
          if unread {
            Circle().fill(PrototypeTheme.accent).frame(width: unreadSize, height: unreadSize)
          }
        }
        .overlay(alignment: .bottomTrailing) {
          if let taskBadge {
            Image(systemName: taskBadge.symbol)
              .font(.system(size: badgeSize * 2 / 3, weight: .semibold))
              .foregroundStyle(PrototypeTheme.accent)
              .frame(width: badgeSize, height: badgeSize)
              .background(badgeBackground, in: Circle())
              .offset(x: badgeOffset, y: badgeOffset)
          }
        }
        .accessibilityHidden(true)
      content.frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(minHeight: 64)
    .padding(.vertical, 2)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }
}

struct WorkRow: View {
  let item: PrototypeWorkItem
  var badgeBackground = PrototypeTheme.surface
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    CompactRow(
      symbol: item.section == .tasks ? "checklist" : item.status.symbol,
      symbolColor: item.status == .approvedDemo ? PrototypeTheme.accent : .secondary,
      taskBadge: PrototypeTaskBadge(section: item.section, status: item.status),
      badgeBackground: badgeBackground
    ) {
      VStack(alignment: .leading, spacing: 3) {
        WorkItemTitle(item: item)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.primary)
          .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
        Group {
          if dynamicTypeSize.isAccessibilitySize {
            Text(LocalizedStringKey(item.summaryKey))
            Text(LocalizedStringKey(item.status.titleKey))
          } else {
            HStack(spacing: 4) {
              Text(LocalizedStringKey(item.summaryKey)).lineLimit(1)
              Text("·")
                .accessibilityHidden(true)
              Text(LocalizedStringKey(item.status.titleKey))
                .fixedSize(horizontal: true, vertical: false)
            }
          }
        }
        .font(.caption)
        .foregroundStyle(PrototypeTheme.secondaryText)
      }
    }
  }
}

struct CitationList: View {
  let sourceIDs: [String]
  let contextID: String
  @Environment(PrototypeStore.self) private var store
  @State private var expanded = false
  @State private var selectedSource: PrototypeSource?

  var body: some View {
    DisclosureGroup(isExpanded: $expanded) {
      if sourceIDs.isEmpty {
        Text("citations.none")
          .font(.subheadline)
          .foregroundStyle(PrototypeTheme.secondaryText)
      }
      ForEach(sourceIDs, id: \.self) { id in
        if let source = store.source(id) {
          Button {
            selectedSource = source
          } label: {
            Label(LocalizedStringKey(source.titleKey), systemImage: "doc.text")
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
              .multilineTextAlignment(.leading)
          }
          .accessibilityIdentifier("source.\(contextID).\(id)")
        } else {
          Text("citations.unavailable")
        }
      }
    } label: {
      Label("citations.title", systemImage: "link")
        .font(.subheadline.weight(.medium))
        .accessibilityIdentifier("citations.\(contextID)")
    }
    .sheet(item: $selectedSource) { source in
      SourceDetailView(source: source)
        .presentationSizing(.form)
    }
  }
}

struct SourceDetailView: View {
  let source: PrototypeSource
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Form {
        Section {
          Text(LocalizedStringKey(source.titleKey))
            .font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
          LabeledContent("source.amount") {
            Text(source.amountVND, format: .currency(code: "VND").precision(.fractionLength(0)))
              .monospacedDigit()
              .accessibilityIdentifier("source.amount")
          }
          LabeledContent("source.date") {
            Text(source.date, format: .dateTime.day().month(.wide).year())
          }
          LabeledContent("source.account", value: String(localized: "source.account.sample"))
          Text(LocalizedStringKey(source.noteKey))
        }
        Section {
          Text("source.synthetic.body")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
      .environment(\.timeZone, TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt)
      .navigationTitle("source.detail")
      .navigationBarTitleDisplayMode(.inline)
      .accessibilityIdentifier("source.detail")
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("action.close") { dismiss() }
            .accessibilityIdentifier("source.close")
        }
      }
    }
  }
}

struct DockSurface: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  func body(content: Content) -> some View {
    if reduceTransparency {
      content
        .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).stroke(PrototypeTheme.separator))
    } else {
      content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28))
    }
  }
}

struct MainPageStyle: ViewModifier {
  let title: LocalizedStringKey
  @Environment(\.prototypeWide) private var wide

  func body(content: Content) -> some View {
    content
      .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
      .navigationTitle(title)
      .toolbarTitleDisplayMode(.inlineLarge)
      .toolbar { ToolbarItem(placement: .primaryAction) { PrototypeMenu() } }
  }
}
