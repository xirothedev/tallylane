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
          VStack(alignment: .leading, spacing: Metrics.gapTight) {
            Text("chat.trigger.urgent.sample").font(.caption.weight(.semibold))
            Text(LocalizedStringKey(item.titleKey)).font(.subheadline)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        } icon: {
          Image(systemName: "exclamationmark.circle")
        }
        .padding(Metrics.margin)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
      }
      .buttonStyle(.plain)
      .disabled(store.chatCompositionActive)
      .padding(.horizontal, Metrics.margin)
      .accessibilityIdentifier("chat.urgent.notice")
    }
  }
}
