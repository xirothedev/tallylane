import SwiftUI
import TallylanePrototype

struct UrgentNoticeBanner: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(\.openMainTriggerInbox) private var openInbox

  @AppStorage(NotificationPreference.urgentInbox) private var urgentInbox = true

  var body: some View {
    if urgentInbox, let notice = store.urgentNotice, let item = store.inboxItem(notice.inboxID) {
      Button {
        openInbox(notice.id)
      } label: {
        Label {
          VStack(alignment: .leading, spacing: 3) {
            Text("chat.trigger.urgent.sample").font(.caption.weight(.semibold))
            Text(LocalizedStringKey(item.titleKey)).font(.subheadline)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        } icon: {
          Image(systemName: "exclamationmark.circle")
        }
        .padding(12)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 14))
      }
      .buttonStyle(.plain)
      .disabled(store.chatCompositionActive)
      .padding(.horizontal, 16)
      .accessibilityIdentifier("chat.urgent.notice")
    }
  }
}
