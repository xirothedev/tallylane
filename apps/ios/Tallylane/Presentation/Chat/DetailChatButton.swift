import SwiftUI
import TallylanePrototype

enum DetailChatRoute: Hashable, Identifiable {
  case context(ChatContext)
  case automation(String)
  case thread(String)

  var id: Self { self }

  func chatView(focusOnOpen: Bool = false, onClose: (() -> Void)? = nil) -> ChatPlaceholderView {
    switch self {
    case .context(let context):
      ChatPlaceholderView(context: context, focusOnOpen: focusOnOpen, onClose: onClose)
    case .automation(let id):
      ChatPlaceholderView(automationID: id, focusOnOpen: focusOnOpen, onClose: onClose)
    case .thread(let id):
      ChatPlaceholderView(threadID: id, focusOnOpen: focusOnOpen, onClose: onClose)
    }
  }
}

extension EnvironmentValues {
  /// Nil outside the app shell, where each button presents its own chat.
  @Entry var detailChat: Binding<DetailChatRoute?>?
}

struct DetailChatButton: View {
  let route: DetailChatRoute
  let accessibilityID: String
  /// Shows a text button instead of the round glyph, for a second chat on the same screen.
  var title: LocalizedStringKey?
  @Environment(\.detailChat) private var shared
  @State private var local: DetailChatRoute?
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var transition

  private var selection: Binding<DetailChatRoute?> { shared ?? $local }

  private var isAutomation: Bool {
    if case .automation = route { return true }
    return false
  }

  var body: some View {
    Button {
      selection.wrappedValue = route
    } label: {
      label
        .matchedTransitionSource(id: route, in: transition) { source in
          source.clipShape(RoundedRectangle(cornerRadius: 22))
        }
    }
    .modifier(
      GlassControlSurface(
        shape: title == nil ? AnyShape(Circle()) : AnyShape(Capsule()),
        interactive: !reduceMotion, compactControls: title == nil)
    )
    .buttonStyle(.plain)
    .accessibilityLabel(Text(isAutomation ? "chat.automation.open" : "chat.context.open"))
    .accessibilityIdentifier(accessibilityID)
    .sheet(
      isPresented: Binding(
        get: { (width == .compact || shared == nil) && selection.wrappedValue == route },
        set: { presenting in
          if !presenting, selection.wrappedValue == route { selection.wrappedValue = nil }
        }
      )
    ) {
      let chat = route.chatView(onClose: { selection.wrappedValue = nil })
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
      if reduceMotion {
        chat
      } else {
        chat.navigationTransition(.zoom(sourceID: route, in: transition))
      }
    }
  }

  @ViewBuilder private var label: some View {
    let glyph = PrototypeGlyph(symbol: isAutomation ? "bubble.left" : AppDestination.chat.symbol)
      .frame(width: 18, height: 18)
    if let title {
      HStack(spacing: Metrics.gap) {
        glyph
        Text(title).font(.subheadline.weight(.semibold))
      }
      .padding(.horizontal, Metrics.margin)
      .frame(minHeight: Metrics.rowMin)
      .contentShape(Capsule())
    } else {
      glyph
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
  }
}
