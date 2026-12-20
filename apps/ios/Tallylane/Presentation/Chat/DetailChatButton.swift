import SwiftUI
import TallylanePrototype

enum DetailChatRoute: Hashable, Identifiable {
  case context(ChatContext)
  case automation(String)

  var id: Self { self }

  func chatView(focusOnOpen: Bool = false, onClose: (() -> Void)? = nil) -> ChatPlaceholderView {
    switch self {
    case .context(let context):
      ChatPlaceholderView(context: context, focusOnOpen: focusOnOpen, onClose: onClose)
    case .automation(let id):
      ChatPlaceholderView(automationID: id, focusOnOpen: focusOnOpen, onClose: onClose)
    }
  }
}

extension EnvironmentValues {
  @Entry var detailChat: Binding<DetailChatRoute?> = .constant(nil)
}

struct DetailChatButton: View {
  let route: DetailChatRoute
  let accessibilityID: String
  @Environment(\.detailChat) private var selection
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var transition

  private var isAutomation: Bool {
    if case .automation = route { return true }
    return false
  }

  var body: some View {
    Button {
      selection.wrappedValue = route
    } label: {
      Image(systemName: isAutomation ? "bubble.left" : AppDestination.chat.symbol)
        .font(.system(size: 16, weight: .medium))
        .frame(width: 44, height: 44)
        .contentShape(Circle())
        .matchedTransitionSource(id: route, in: transition) { source in
          source.clipShape(RoundedRectangle(cornerRadius: 22))
        }
    }
    .modifier(GlassControlSurface(shape: Circle(), interactive: !reduceMotion))
    .accessibilityLabel(Text(isAutomation ? "chat.automation.open" : "chat.context.open"))
    .accessibilityIdentifier(accessibilityID)
    .sheet(
      isPresented: Binding(
        get: { width == .compact && selection.wrappedValue == route },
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
}
