import SwiftUI

enum DockPanel: Equatable { case destinations, create }

struct CompactDock: View {
  static let clearance: CGFloat = 70

  let selection: AppDestination
  let availableWidth: CGFloat
  @Binding var chatPresented: Bool
  @Binding var panel: DockPanel?
  @Binding var searchQuery: String
  let searchFocus: FocusState<Bool>.Binding
  let searchActive: Bool
  let closeSearch: () -> Void
  let select: (AppDestination) -> Void
  let createTask: () -> Void
  var createDocument: (() -> Void)?
  var createTransaction: (() -> Void)?
  var importTransaction: (() -> Void)?
  var createAutomation: (() -> Void)?
  var startingAutomation: Binding<Bool> = .constant(false)

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var indicator
  @Namespace private var chatTransition
  @Namespace private var dockTransition
  @AccessibilityFocusState private var panelFocused: Bool

  private var navigationWidth: CGFloat {
    min(308, max(0, availableWidth - 32 - 62))
  }

  var body: some View {
    dockSurface
      .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: searchActive)
      .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: panel)
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .sheet(
        isPresented: $chatPresented,
        onDismiss: { startingAutomation.wrappedValue = false },
        content: {
          let chat = ChatPlaceholderView(
            context: .general, startAutomation: startingAutomation.wrappedValue
          )
          .presentationDetents([.large])
          .presentationDragIndicator(.visible)
          if reduceMotion {
            chat
          } else {
            chat.navigationTransition(.zoom(sourceID: AppDestination.chat, in: chatTransition))
          }
        }
      )
  }

  @ViewBuilder private var dockSurface: some View {
    if #available(iOS 26.0, *) {
      GlassEffectContainer(spacing: 12) { dockContent }
    } else {
      dockContent
    }
  }

  private var dockContent: some View {
    ZStack(alignment: .bottomTrailing) {
      if panel == nil {
        HStack(spacing: 10) {
          Group {
            if searchActive {
              searchControls
            } else {
              HStack(spacing: 4) {
                destinationButton(.inbox)
                destinationButton(.work)
                destinationButton(.transactions)
                moreButton
              }
              .padding(4)
              .frame(width: navigationWidth)
              .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selection)
              .modifier(GlassControlSurface(shape: Capsule(), interactive: !reduceMotion))
              .dockGlassID("navigation", in: dockTransition)
            }
          }
          Color.clear.frame(width: 52, height: 52).allowsHitTesting(false)
        }
        .transition(.identity)
      }

      Color.clear
        .frame(width: 52, height: 52)
        .matchedTransitionSource(id: AppDestination.chat, in: chatTransition) { source in
          source.clipShape(RoundedRectangle(cornerRadius: 26))
        }
        .allowsHitTesting(false)

      if let panel {
        actionPanel(panel)
          .padding(.trailing, panel == .destinations ? 62 : 0)
      } else {
        Button {
          searchFocus.wrappedValue = false
          panel = .create
        } label: {
          Image(systemName: "plus")
            .font(.system(size: 20, weight: .medium))
            .frame(width: 52, height: 52)
            .contentShape(Circle())
        }
        .foregroundStyle(PrototypeTheme.accent)
        .modifier(GlassControlSurface(shape: Circle(), interactive: !reduceMotion))
        .dockGlassID("add", in: dockTransition)
        .accessibilityLabel(Text("dock.add"))
        .accessibilityIdentifier("dock.add")
      }
    }
  }

  private var moreButton: some View {
    Button {
      panel = .destinations
    } label: {
      HStack(spacing: 4) {
        Image(systemName: isSecondaryDestination ? selection.symbol : "ellipsis")
          .font(.system(size: 19, weight: .medium))
        if isSecondaryDestination {
          Image(systemName: "chevron.up.chevron.down")
            .font(.system(size: 8, weight: .semibold))
        }
      }
      .foregroundStyle(isSecondaryDestination ? PrototypeTheme.accent : Color.primary)
      .frame(minWidth: 44, idealWidth: 56, maxWidth: 72, minHeight: 44, maxHeight: 44)
      .background {
        if isSecondaryDestination {
          Capsule()
            .fill(PrototypeTheme.accent.opacity(0.15))
            .matchedGeometryEffect(id: "selection", in: indicator)
        }
      }
      .contentShape(Capsule())
    }
    .accessibilityLabel(Text("dock.more"))
    .accessibilityValue(isSecondaryDestination ? Text(selection.title) : Text(""))
    .accessibilityAddTraits(isSecondaryDestination ? .isSelected : [])
    .accessibilityIdentifier("navigation.more")
  }

  private var isSecondaryDestination: Bool {
    selection == .search || selection == .settings || selection == .sync || selection == .documents
  }

  private func actionPanel(_ active: DockPanel) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      switch active {
      case .destinations:
        ForEach([AppDestination.search, .documents, .settings, .sync]) { destination in
          actionRow(
            destination.title, symbol: destination.symbol,
            id: destination == .search
              ? destination.accessibilityID : "menu.\(destination.rawValue)"
          ) {
            panel = nil
            select(destination)
          }
          .accessibilityAddTraits(destination == selection ? .isSelected : [])
          .modifier(DockPanelFocus(focus: $panelFocused, isFirst: destination == .search))
        }
      case .create:
        actionRow(
          AppDestination.chat.title, symbol: AppDestination.chat.symbol, id: "chat.open"
        ) {
          panel = nil
          chatPresented = true
        }
        .accessibilityFocused($panelFocused)
        if let createTransaction {
          Divider().overlay(PrototypeTheme.separator).padding(.horizontal, 12)
          actionRow("dock.transaction", symbol: "square.and.pencil", id: "dock.transaction") {
            panel = nil
            createTransaction()
          }
        }
        if let importTransaction {
          actionRow("dock.transaction.photo", symbol: "photo", id: "dock.transaction.photo") {
            panel = nil
            importTransaction()
          }
        }
        actionRow("dock.task.create", symbol: "checkmark.circle", id: "dock.task.create") {
          panel = nil
          createTask()
        }
        if let createDocument {
          actionRow("document.create", symbol: "doc.badge.plus", id: "dock.document.create") {
            panel = nil
            createDocument()
          }
        }
        if let createAutomation {
          actionRow("automation.create", symbol: "bolt.badge.clock", id: "dock.automation.create") {
            panel = nil
            createAutomation()
          }
        }
      }
    }
    .padding(8)
    .frame(width: active == .destinations ? navigationWidth : min(265, availableWidth - 32))
    .modifier(
      GlassControlSurface(shape: RoundedRectangle(cornerRadius: 24), interactive: false)
    )
    .dockGlassID(active == .create ? "add" : "navigation", in: dockTransition)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) { panel = nil }
    .accessibilityIdentifier(active == .create ? "dock.actions" : "dock.destinations")
    .onAppear { panelFocused = true }
  }

  private func actionRow(
    _ title: LocalizedStringKey, symbol: String, id: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: symbol)
          .font(.system(size: 16, weight: .semibold))
          .frame(width: 24)
          .accessibilityHidden(true)
        Text(title).font(.body.weight(.medium))
      }
      .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
      .padding(.horizontal, 12)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(id)
  }

  private var searchControls: some View {
    HStack(spacing: 8) {
      Button(action: closeSearch) {
        Image(systemName: "chevron.backward")
          .font(.body.weight(.semibold))
          .frame(width: 48, height: 48)
          .contentShape(Circle())
      }
      .foregroundStyle(.primary)
      .modifier(GlassControlSurface(shape: Circle(), interactive: !reduceMotion))
      .accessibilityLabel(Text("search.exit"))
      .accessibilityIdentifier("search.exit")
      SearchField(query: $searchQuery, focus: searchFocus)
        .dockGlassID("navigation", in: dockTransition)
    }
  }

  private func destinationButton(_ item: AppDestination) -> some View {
    let selected = selection == item
    return Button {
      select(item)
    } label: {
      Image(systemName: item.symbol)
        .font(.system(size: 19, weight: .medium))
        .foregroundStyle(selected ? PrototypeTheme.accent : Color.primary)
        .frame(minWidth: 44, idealWidth: 56, maxWidth: 72, minHeight: 44, maxHeight: 44)
        .background {
          if selected {
            Capsule()
              .fill(PrototypeTheme.accent.opacity(0.15))
              .matchedGeometryEffect(id: "selection", in: indicator)
          }
        }
        .contentShape(Capsule())
    }
    .accessibilityLabel(Text(item.title))
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier(item.accessibilityID)
  }
}

private struct DockPanelFocus: ViewModifier {
  let focus: AccessibilityFocusState<Bool>.Binding
  let isFirst: Bool

  func body(content: Content) -> some View {
    if isFirst { content.accessibilityFocused(focus) } else { content }
  }
}

struct GlassControlSurface<S: Shape>: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  let shape: S
  let interactive: Bool
  var compactControls = true

  func body(content: Content) -> some View {
    if compactControls {
      surface(
        content.buttonStyle(.plain).font(.title3).dynamicTypeSize(...DynamicTypeSize.xxxLarge))
    } else {
      surface(content)
    }
  }

  @ViewBuilder
  private func surface<Controls: View>(_ controls: Controls) -> some View {
    if #available(iOS 26.0, *), !reduceTransparency {
      controls.glassEffect(.regular.interactive(interactive), in: shape)
    } else {
      controls
        .background(PrototypeTheme.raised, in: shape)
        .overlay(shape.stroke(PrototypeTheme.separator))
    }
  }
}

extension View {
  @ViewBuilder fileprivate func dockGlassID(_ id: String, in namespace: Namespace.ID) -> some View {
    if #available(iOS 26.0, *) {
      glassEffectID(id, in: namespace)
    } else {
      self
    }
  }
}

extension EnvironmentValues {
  @Entry var usesCompactDock = false
}

/// Reserve space inside each scrollable page, where SwiftUI can keep the last
/// control reachable while letting the scroll content render behind the glass.
struct CompactDockClearance: ViewModifier {
  @Environment(\.usesCompactDock) private var usesCompactDock

  func body(content: Content) -> some View {
    content.safeAreaInset(edge: .bottom, spacing: 0) {
      if usesCompactDock {
        Color.clear.frame(height: CompactDock.clearance)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }
}

private struct DockPreview: View {
  let searching: Bool
  @FocusState private var focus: Bool
  @State private var query = "tiền thuê"

  var body: some View {
    CompactDock(
      selection: searching ? .search : .work, availableWidth: 402, chatPresented: .constant(false),
      panel: .constant(nil),
      searchQuery: $query, searchFocus: $focus, searchActive: searching,
      closeSearch: {}, select: { _ in }, createTask: {})
  }
}

#Preview("Work") { DockPreview(searching: false) }

#Preview("Search · Dark") { DockPreview(searching: true).preferredColorScheme(.dark) }
