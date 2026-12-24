import SwiftUI
import TallylanePrototype

struct ChatMentionPicker: View {
  let current: ChatContext
  let search: String
  let onSelect: (ChatContext) -> Void
  @Environment(PrototypeStore.self) private var store
  @Environment(\.locale) private var locale
  @State private var group: Group?

  private enum Group {
    case work, inbox
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let group {
        Button("chat.mention.back", systemImage: "chevron.left") { self.group = nil }
          .font(.caption.weight(.medium))
          .frame(minHeight: 44)
          .accessibilityIdentifier("chat.mention.back")
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            switch group {
            case .work:
              let items = store.visibleWork.filter { matches(workTitle($0)) }
              if items.isEmpty { empty }
              ForEach(Array(items.prefix(8))) { item in
                Button {
                  PrototypeHaptics.selection()
                  onSelect(.work(item.id))
                } label: {
                  Label {
                    WorkItemTitle(item: item)
                  } icon: {
                    Image(systemName: item.status.symbol)
                  }
                  .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("chat.mention.work.\(item.id)")
              }
            case .inbox:
              let items = store.orderedInbox.filter { matches(localized($0.titleKey)) }
              if items.isEmpty { empty }
              ForEach(Array(items.prefix(8))) { item in
                Button {
                  PrototypeHaptics.selection()
                  onSelect(.inbox(item.id))
                } label: {
                  Label(LocalizedStringKey(item.titleKey), systemImage: "tray")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("chat.mention.inbox.\(item.id)")
              }
            }
          }
        }
        .frame(maxHeight: 220)
      } else {
        currentItem
        Button {
          group = .work
        } label: {
          Label("navigation.work", systemImage: "checklist")
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier("chat.mention.group.work")
        Button {
          group = .inbox
        } label: {
          Label("navigation.inbox", systemImage: "tray")
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier("chat.mention.group.inbox")
      }
    }
    .buttonStyle(.plain)
    .modifier(ChatComposerExtensionContent())
  }

  @ViewBuilder private var currentItem: some View {
    switch current {
    case .work(let id):
      if let item = store.item(id) {
        Button {
          PrototypeHaptics.selection()
          onSelect(current)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text("chat.mention.current").font(.caption).foregroundStyle(.secondary)
            WorkItemTitle(item: item)
          }
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
      }
    case .inbox(let id):
      if let item = store.inboxItem(id) {
        Button {
          PrototypeHaptics.selection()
          onSelect(current)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text("chat.mention.current").font(.caption).foregroundStyle(.secondary)
            Text(LocalizedStringKey(item.titleKey))
          }
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
      }
    case .general:
      EmptyView()
    }
  }

  private var empty: some View {
    Text("chat.mention.empty")
      .font(.subheadline)
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
  }

  private func localized(_ key: String) -> String {
    locale.appString(String.LocalizationValue(key))
  }

  private func workTitle(_ item: PrototypeWorkItem) -> String {
    item.customTitle ?? localized(item.titleKey)
  }

  private func matches(_ title: String) -> Bool {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
      .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
    return query.isEmpty
      || title.folding(
        options: [.caseInsensitive, .diacriticInsensitive], locale: locale
      ).contains(query)
  }
}

struct ChatComposerExtensionContent: ViewModifier {
  func body(content: Content) -> some View {
    content
      .padding(.horizontal, 14)
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}
