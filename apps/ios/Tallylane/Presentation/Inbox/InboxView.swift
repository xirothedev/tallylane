import SwiftUI
import TallylanePrototype

struct InboxView: View {
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  var draftEntries: [DraftInboxEntry] = []
  var onOpenDraft: ((UUID) -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.prototypeWide) private var wide

  var body: some View {
    Group {
      if store.inbox.isEmpty && draftEntries.isEmpty {
        PrototypeStateView(scope: "inbox")
      } else {
        List {
          if !draftEntries.isEmpty {
            Section("entry.drafts.inbox.title") {
              ForEach(draftEntries) { entry in
                Button {
                  onOpenDraft?(entry.id)
                } label: {
                  VStack(alignment: .leading, spacing: 3) {
                    Text("entry.drafts.inbox.item")
                      .font(.subheadline.weight(.medium))
                    Text(entry.summary)
                      .font(.caption)
                      .foregroundStyle(PrototypeTheme.secondaryText)
                  }
                  .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .listRowBackground(wide ? PrototypeTheme.page : PrototypeTheme.surface)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowSeparator(.hidden)
                .accessibilityIdentifier("inbox.row.draft.\(entry.id.uuidString)")
              }
            }
          }
          ForEach(store.inbox) { item in
            Group {
              if let onSelect {
                Button {
                  onSelect(item.id)
                } label: {
                  InboxRow(item: item, taskBadge: store.taskBadge(for: item))
                }
                .buttonStyle(.plain)
              } else {
                NavigationLink(value: PrototypeRoute.inbox(item.id)) {
                  InboxRow(item: item, taskBadge: store.taskBadge(for: item))
                }
              }
            }
            .listRowBackground(
              (wide ? PrototypeTheme.page : PrototypeTheme.surface)
                .overlay(item.id == selectedID ? PrototypeTheme.accent.opacity(0.12) : .clear)
            )
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .listRowSeparator(.hidden)
            .accessibilityAddTraits(item.id == selectedID ? .isSelected : [])
            .accessibilityIdentifier("inbox.row.\(item.id)")
            .contextMenu {
              Button(item.isRead ? "inbox.markUnread" : "inbox.markRead") {
                if item.isRead {
                  store.markUnread(item.id)
                } else {
                  store.markRead(item.id)
                }
              }
            }
          }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("inbox.content")
      }
    }
    .modifier(MainPageStyle(title: "navigation.inbox"))
  }
}

private struct InboxRow: View {
  let item: PrototypeInboxItem
  let taskBadge: PrototypeTaskBadge?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.calendar) private var calendar

  private var symbol: String {
    switch item.kind {
    case .draft: "doc.text"
    case .finding: "chart.bar"
    case .review: "questionmark.circle"
    case .result: "checkmark.circle"
    case .task: "checklist"
    }
  }

  var body: some View {
    CompactRow(
      symbol: symbol, symbolColor: item.isRead ? .secondary : PrototypeTheme.accent,
      unread: !item.isRead, taskBadge: taskBadge
    ) {
      Group {
        if dynamicTypeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: 4) {
            rowText
            publicationAge
          }
        } else {
          HStack(alignment: .top, spacing: 8) {
            rowText
            publicationAge
          }
        }
      }
    }
    .accessibilityValue(accessibilityStatus)
  }

  private var rowText: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(LocalizedStringKey(item.titleKey))
        .font(.subheadline.weight(item.isRead ? .medium : .semibold))
        .foregroundStyle(.primary)
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
      Text(LocalizedStringKey(item.bodyKey))
        .font(.caption)
        .foregroundStyle(PrototypeTheme.secondaryText)
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var publicationAge: some View {
    TimelineView(.periodic(from: .now, by: 60)) { context in
      if let age = PublicationAge.calculate(
        publishedAt: item.publishedAt, now: context.date, calendar: calendar
      ) {
        ageText(age)
          .font(.caption)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .fixedSize()
          .accessibilityIdentifier("inbox.age.\(item.id)")
      }
    }
  }

  private var accessibilityStatus: Text {
    let read = Text(LocalizedStringKey(item.isRead ? "inbox.read" : "inbox.unread"))
    guard let taskBadge else { return read }
    let task = Text(LocalizedStringKey(taskBadge.titleKey))
    return Text("\(read), \(task)")
  }

  private func ageText(_ age: PublicationAge) -> Text {
    switch age {
    case .justNow: return Text("inbox.age.justNow")
    case .today: return Text("inbox.age.today")
    case .days(let count):
      let number = Text(count, format: .number)
      let unit = Text(LocalizedStringKey(count == 1 ? "inbox.age.day" : "inbox.age.days"))
      return Text("\(number) \(unit)")
    }
  }
}

struct InboxDetailView: View {
  @Environment(\.openContextChat) private var openContextChat
  let itemID: String
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Group {
      if let item = store.inboxItem(itemID) {
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            DetailTitle(title: LocalizedStringKey(item.titleKey))
            PropertyChipGroup {
              PropertyChip(symbol: kindSymbol(item), title: kindTitle(item))
              PropertyChip(
                symbol: item.isRead ? "envelope.open" : "circle.fill",
                title: LocalizedStringKey(item.isRead ? "inbox.read" : "inbox.unread"))
              if let badge = store.taskBadge(for: item) {
                PropertyChip(
                  symbol: badge.symbol, title: LocalizedStringKey(badge.titleKey))
              }
            }
            Text(LocalizedStringKey(item.bodyKey))
              .font(.body)
              .textSelection(.enabled)
            DetailSectionTitle(title: "citations.title")
            CitationList(sourceIDs: item.sourceIDs, contextID: item.id)
            if item.kind == .draft, let id = item.workID, let draft = store.item(id) {
              DraftSummary(item: draft)
            } else {
              contextActions(item)
            }
            if let workID = item.workID, let work = store.item(workID), work.section != .suggested {
              NavigationLink("inbox.viewWork", value: PrototypeRoute.work(workID))
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityIdentifier("inbox.work.\(item.id)")
            }
            Button("action.dismiss", role: .destructive) {
              store.dismissInbox(item.id)
              dismiss()
            }
            .font(.subheadline)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityIdentifier("inbox.dismiss.\(item.id)")
          }
          .padding(24)
          .frame(maxWidth: 680, alignment: .leading)
          .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("inbox.detail.\(item.id)")
        .safeAreaInset(edge: .bottom, spacing: 0) {
          DetailActionBar {
            Button {
              openContextChat(.inbox(item.id))
            } label: {
              Image(systemName: "bubble.left.and.bubble.right")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("chat.context.open"))
            .accessibilityIdentifier("chat.context.inbox")
          }
        }
        .onAppear { store.markRead(item.id) }
      } else {
        ContentUnavailableView(
          "detail.empty.title", systemImage: "tray",
          description: Text("detail.empty.body"))
      }
    }
    .background(detailSurface)
    .navigationTitle("inbox.detail.title")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func kindSymbol(_ item: PrototypeInboxItem) -> String {
    switch item.kind {
    case .draft: "doc.text"
    case .finding: "chart.bar"
    case .review: "questionmark.circle"
    case .result: "checkmark.circle"
    case .task: "checklist"
    }
  }

  private func kindTitle(_ item: PrototypeInboxItem) -> LocalizedStringKey {
    switch item.kind {
    case .task: "inbox.task.label"
    case .review: "inbox.review.label"
    default: "inbox.suggestion.label"
    }
  }

  @ViewBuilder private func contextActions(_ item: PrototypeInboxItem) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      if item.kind == .finding || item.kind == .result {
        ViewThatFits(in: .horizontal) {
          HStack { ratingButtons(item) }
          VStack(alignment: .leading) { ratingButtons(item) }
        }
      }
      if item.kind == .finding {
        Button("inbox.createDraft", systemImage: "bolt.badge.clock") {
          store.draftFromInbox(item.id)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("inbox.createDraft.\(item.id)")
      }
      if let id = item.workID, store.item(id)?.section == .suggested {
        Button("task.accept", systemImage: "plus") { store.acceptSuggestion(id) }
          .buttonStyle(.borderedProminent)
          .accessibilityIdentifier("task.accept.\(id)")
      } else if item.kind == .review, let id = item.workID, store.item(id) != nil {
        NavigationLink("inbox.review.action", value: PrototypeRoute.work(id))
          .buttonStyle(.borderedProminent)
      } else if item.kind != .task {
        Button("inbox.createTask", systemImage: "checklist") { store.taskFromInbox(item.id) }
          .buttonStyle(.bordered)
          .accessibilityIdentifier("inbox.createTask.\(item.id)")
      }
    }
    .controlSize(.large)
  }

  @Environment(\.prototypeWide) private var wide
  private var detailSurface: Color { wide ? PrototypeTheme.page : PrototypeTheme.canvas }

  @ViewBuilder private func ratingButtons(_ item: PrototypeInboxItem) -> some View {
    Button(
      "inbox.helpful", systemImage: item.isHelpful == true ? "hand.thumbsup.fill" : "hand.thumbsup"
    ) {
      store.rate(item.id, helpful: true)
    }
    .buttonStyle(.bordered)
    .accessibilityAddTraits(item.isHelpful == true ? .isSelected : [])
    Button(
      "inbox.unhelpful",
      systemImage: item.isHelpful == false ? "hand.thumbsdown.fill" : "hand.thumbsdown"
    ) {
      store.rate(item.id, helpful: false)
    }
    .buttonStyle(.bordered)
    .accessibilityAddTraits(item.isHelpful == false ? .isSelected : [])
  }
}
