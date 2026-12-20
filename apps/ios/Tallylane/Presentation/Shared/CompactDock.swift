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

  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @Namespace var indicator
  @Namespace var chatTransition
  @Namespace var dockTransition
  @AccessibilityFocusState var panelFocused: Bool

  var navigationWidth: CGFloat {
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

/// Reserve space inside each scrollable page, where SwiftUI can keep the last control reachable
/// while letting the scroll content render behind the glass.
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
