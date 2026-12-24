import SwiftUI
import TallylanePrototype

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
