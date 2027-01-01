import SwiftUI
import TallylanePrototype

struct BoundThreadList: View {
  let binding: ThreadBinding
  @Environment(PrototypeStore.self) private var store
  @Environment(\.detailChat) private var detailChat
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var presentedThreadID: String?

  var body: some View {
    let threads = store.threadsBound(to: binding)
    if !threads.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text("chat.threads.list")
          .font(.caption.weight(.semibold))
          .foregroundStyle(PrototypeTheme.secondaryText)
        ForEach(threads) { thread in
          Button {
            if width == .compact {
              presentedThreadID = thread.id
            } else {
              detailChat?.wrappedValue = .thread(thread.id)
            }
          } label: {
            HStack(spacing: 8) {
              Image(systemName: "bubble.left.and.bubble.right")
                .accessibilityHidden(true)
              Text(thread.title)
                .lineLimit(2)
              Spacer(minLength: 0)
              Text(statusKey(thread.status))
                .font(.caption)
                .foregroundStyle(PrototypeTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("bound.thread.\(thread.id)")
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("bound.threads")
      .sheet(
        isPresented: Binding(
          get: { presentedThreadID != nil },
          set: { if !$0 { presentedThreadID = nil } })
      ) {
        if let presentedThreadID {
          ChatPlaceholderView(
            threadID: presentedThreadID, onClose: { self.presentedThreadID = nil }
          )
          .presentationDetents([.large])
          .presentationDragIndicator(reduceMotion ? .hidden : .visible)
        }
      }
    }
  }

  func statusKey(_ status: AgentThreadStatus) -> LocalizedStringKey {
    switch status {
    case .working: "chat.thread.working"
    case .waitingForUser: "chat.thread.waiting"
    case .readyForReview: "chat.thread.ready"
    case .completed: "chat.thread.done"
    case .failed: "chat.thread.failed"
    case .cancelled: "chat.thread.cancelled"
    }
  }
}
