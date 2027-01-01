import SwiftUI

/// The iPhone bar: four labelled destinations, with Add beside them so it never covers content.
struct CompactDock: View {
  static let clearance: CGFloat = 80
  static let destinations: [AppDestination] = [.overview, .transactions, .inbox, .work]

  let selection: AppDestination
  let availableWidth: CGFloat
  @Binding var creating: Bool
  let select: (AppDestination) -> Void
  let createTask: () -> Void
  var createDocument: (() -> Void)?
  var createTransaction: (() -> Void)?
  var importTransaction: (() -> Void)?
  var createAutomation: (() -> Void)?

  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @Namespace var indicator
  @Namespace var dockTransition
  @AccessibilityFocusState var panelFocused: Bool

  var body: some View {
    dockSurface
      .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: creating)
      .padding(.horizontal, Metrics.margin)
      .padding(.vertical, Metrics.gap)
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
  @ViewBuilder func dockGlassID(_ id: String, in namespace: Namespace.ID) -> some View {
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

/// Lets content scroll under the dock while its last row can still be brought above it.
struct CompactDockClearance: ViewModifier {
  @Environment(\.usesCompactDock) private var usesCompactDock

  func body(content: Content) -> some View {
    content.safeAreaPadding(.bottom, usesCompactDock ? CompactDock.clearance : 0)
  }
}

#Preview("Overview") {
  CompactDock(
    selection: .overview, availableWidth: 402, creating: .constant(false), select: { _ in },
    createTask: {})
}

#Preview("Add · Dark") {
  CompactDock(
    selection: .work, availableWidth: 402, creating: .constant(true), select: { _ in },
    createTask: {}
  )
  .preferredColorScheme(.dark)
}
