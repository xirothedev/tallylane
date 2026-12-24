import SwiftUI

extension CompactDock {
  @ViewBuilder var dockSurface: some View {
    if #available(iOS 26.0, *) {
      GlassEffectContainer(spacing: 12) { dockContent }
    } else {
      dockContent
    }
  }

  var dockContent: some View {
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
          PrototypeHaptics.impact()
          searchFocus.wrappedValue = false
          panel = .create
        } label: {
          PrototypeGlyph(symbol: "plus", weight: .bold)
            .frame(width: 20, height: 20)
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

  var moreButton: some View {
    Button {
      PrototypeHaptics.impact()
      panel = .destinations
    } label: {
      HStack(spacing: 4) {
        PrototypeGlyph(symbol: "gearshape", weight: isSecondaryDestination ? .fill : .regular)
          .frame(width: 22, height: 22)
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

  var isSecondaryDestination: Bool {
    selection == .search || selection == .settings || selection == .sync || selection == .documents
  }

  func actionPanel(_ active: DockPanel) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      switch active {
      case .destinations:
        destinationActions
      case .create:
        createActions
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

  var destinationActions: some View {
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
  }

  @ViewBuilder var createActions: some View {
    actionRow(
      AppDestination.chat.title, symbol: AppDestination.chat.symbol, id: "chat.open"
    ) {
      panel = nil
      PrototypeHaptics.impact()
      chatPresented = true
    }
    .accessibilityFocused($panelFocused)
    if let createTransaction {
      Divider().overlay(PrototypeTheme.separator).padding(.horizontal, 12)
      actionRow("dock.transaction", symbol: "square.and.pencil", id: "dock.transaction") {
        panel = nil
        PrototypeHaptics.impact()
        createTransaction()
      }
    }
    if let importTransaction {
      actionRow("dock.transaction.photo", symbol: "photo", id: "dock.transaction.photo") {
        panel = nil
        PrototypeHaptics.impact()
        importTransaction()
      }
    }
    actionRow("dock.task.create", symbol: "checkmark.circle", id: "dock.task.create") {
      panel = nil
      PrototypeHaptics.impact()
      createTask()
    }
    if let createDocument {
      actionRow("document.create", symbol: "doc.badge.plus", id: "dock.document.create") {
        panel = nil
        PrototypeHaptics.impact()
        createDocument()
      }
    }
    if let createAutomation {
      actionRow("automation.create", symbol: "bolt.badge.clock", id: "dock.automation.create") {
        panel = nil
        PrototypeHaptics.impact()
        createAutomation()
      }
    }
  }

  func actionRow(
    _ title: LocalizedStringKey, symbol: String, id: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 12) {
        PrototypeGlyph(symbol: symbol)
          .frame(width: 18, height: 18)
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

  var searchControls: some View {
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

  func destinationButton(_ item: AppDestination) -> some View {
    let selected = selection == item
    return Button {
      select(item)
    } label: {
      PrototypeGlyph(symbol: item.symbol, weight: selected ? .fill : .regular)
        .frame(width: 22, height: 22)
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

struct DockPanelFocus: ViewModifier {
  let focus: AccessibilityFocusState<Bool>.Binding
  let isFirst: Bool

  func body(content: Content) -> some View {
    if isFirst { content.accessibilityFocused(focus) } else { content }
  }
}
