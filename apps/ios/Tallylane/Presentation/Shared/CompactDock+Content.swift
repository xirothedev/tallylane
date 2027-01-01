import SwiftUI

extension CompactDock {
  @ViewBuilder var dockSurface: some View {
    if #available(iOS 26.0, *) {
      GlassEffectContainer(spacing: Metrics.gapRow) { dockContent }
    } else {
      dockContent
    }
  }

  @ViewBuilder var dockContent: some View {
    if creating {
      createPanel
    } else {
      HStack(spacing: Metrics.gap) {
        HStack(spacing: 0) {
          ForEach(Self.destinations) { destinationButton($0) }
        }
        .padding(4)
        .frame(maxWidth: 420)
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: selection)
        .modifier(GlassControlSurface(shape: Capsule(), interactive: !reduceMotion))
        .dockGlassID("navigation", in: dockTransition)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityIdentifier("dock.navigation")
        addButton
      }
    }
  }

  private var addButton: some View {
    Button {
      PrototypeHaptics.impact()
      creating = true
    } label: {
      PrototypeGlyph(symbol: "plus", weight: .bold)
        .frame(width: Metrics.dockGlyph, height: Metrics.dockGlyph)
        .frame(width: 56, height: 56)
        .contentShape(Circle())
    }
    .foregroundStyle(PrototypeTheme.accent)
    .modifier(GlassControlSurface(shape: Circle(), interactive: !reduceMotion))
    .dockGlassID("add", in: dockTransition)
    .accessibilityLabel(Text("dock.add"))
    .accessibilityShowsLargeContentViewer { Label("dock.add", systemImage: "plus") }
    .accessibilityIdentifier("dock.add")
  }

  private func destinationButton(_ item: AppDestination) -> some View {
    let selected = selection == item
    return Button {
      select(item)
    } label: {
      VStack(spacing: 2) {
        PrototypeGlyph(symbol: item.symbol, weight: selected ? .fill : .regular)
          .frame(width: Metrics.dockGlyph, height: Metrics.dockGlyph)
        // As in a system tab bar, the label keeps its size and the large content viewer enlarges it.
        Text(item.title)
          .font(.caption2.weight(selected ? .semibold : .medium))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .dynamicTypeSize(...DynamicTypeSize.large)
      }
      .foregroundStyle(selected ? PrototypeTheme.accent : Color.primary)
      .padding(.horizontal, 2)
      .frame(maxWidth: .infinity, minHeight: 48)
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
    .accessibilityShowsLargeContentViewer { Label(item.title, systemImage: item.symbol) }
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier(item.accessibilityID)
  }

  private var createPanel: some View {
    VStack(alignment: .leading, spacing: 2) {
      ForEach(Array(createActions.enumerated()), id: \.element.id) { index, action in
        createRow(action)
          .modifier(DockPanelFocus(focus: $panelFocused, isFirst: index == 0))
      }
    }
    .padding(Metrics.gap)
    .frame(width: min(265, availableWidth - 2 * Metrics.margin))
    .modifier(
      GlassControlSurface(
        shape: RoundedRectangle(cornerRadius: Metrics.radiusPanel), interactive: false)
    )
    .dockGlassID("add", in: dockTransition)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) { creating = false }
    .accessibilityIdentifier("dock.actions")
    .onAppear { panelFocused = true }
  }

  private struct CreateAction: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let symbol: String
    let perform: () -> Void
  }

  /// Recording a transaction comes first whenever this build can do it.
  private var createActions: [CreateAction] {
    var actions: [CreateAction] = []
    if let createTransaction {
      actions.append(
        .init(
          id: "dock.transaction", title: "dock.transaction", symbol: "square.and.pencil",
          perform: createTransaction))
    }
    if let importTransaction {
      actions.append(
        .init(
          id: "dock.transaction.photo", title: "dock.transaction.photo", symbol: "photo",
          perform: importTransaction))
    }
    actions.append(
      .init(
        id: "dock.task.create", title: "dock.task.create", symbol: "checkmark.circle",
        perform: createTask))
    if let createDocument {
      actions.append(
        .init(
          id: "dock.document.create", title: "document.create", symbol: "doc.badge.plus",
          perform: createDocument))
    }
    if let createAutomation {
      actions.append(
        .init(
          id: "dock.automation.create", title: "automation.create", symbol: "bolt.badge.clock",
          perform: createAutomation))
    }
    return actions
  }

  private func createRow(_ action: CreateAction) -> some View {
    Button {
      creating = false
      PrototypeHaptics.impact()
      action.perform()
    } label: {
      HStack(spacing: Metrics.gapRow) {
        PrototypeGlyph(symbol: action.symbol)
          .frame(width: Metrics.tileGlyph, height: Metrics.tileGlyph)
          .frame(width: 24)
          .accessibilityHidden(true)
        Text(action.title).font(.body.weight(.medium))
      }
      .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
      .padding(.horizontal, Metrics.gapRow)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(action.id)
  }
}

private struct DockPanelFocus: ViewModifier {
  let focus: AccessibilityFocusState<Bool>.Binding
  let isFirst: Bool

  func body(content: Content) -> some View {
    if isFirst { content.accessibilityFocused(focus) } else { content }
  }
}
