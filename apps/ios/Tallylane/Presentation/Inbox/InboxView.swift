import SwiftUI
import TallylanePrototype

struct InboxView: View {
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  var draftEntries: [DraftInboxEntry] = []
  var onOpenDraft: ((UUID) -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.prototypeWide) private var wide
  @State private var showingDismissed = false

  var body: some View {
    Group {
      if store.inbox.isEmpty && draftEntries.isEmpty {
        PrototypeStateView(scope: "inbox")
      } else {
        List {
          if !draftEntries.isEmpty {
            Section {
              ForEach(draftEntries) { entry in
                Button {
                  onOpenDraft?(entry.id)
                } label: {
                  CompactRow(
                    symbol: "doc.badge.clock", symbolColor: PrototypeTheme.accent,
                    showsDisclosure: true
                  ) {
                    VStack(alignment: .leading, spacing: 3) {
                      Text("entry.drafts.inbox.item")
                        .font(.subheadline.weight(.semibold))
                        .modifier(CompactRowText())
                      Text(entry.summary)
                        .font(.caption)
                        .foregroundStyle(PrototypeTheme.secondaryText)
                        .modifier(CompactRowText())
                    }
                  }
                }
                .buttonStyle(.plain)
                .modifier(CollectionRowStyle())
                .accessibilityIdentifier("inbox.row.draft.\(entry.id.uuidString)")
              }
            } header: {
              CollectionSectionTitle(title: "entry.drafts.inbox.title")
            }
          }
          ForEach(store.orderedInbox.filter { $0.outcome != .dismissed }) { itemRow($0) }
          let dismissed = store.orderedInbox.filter { $0.outcome == .dismissed }
          if !dismissed.isEmpty {
            DisclosureGroup("inbox.dismissed", isExpanded: $showingDismissed) {
              ForEach(dismissed) { itemRow($0) }
            }
            .accessibilityIdentifier("inbox.dismissed")
          }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .navigationLinkIndicatorVisibility(.hidden)
        .accessibilityIdentifier("inbox.content")
      }
    }
    .modifier(MainPageStyle(title: "navigation.inbox"))
  }

  private func itemRow(_ item: PrototypeInboxItem) -> some View {
    Group {
      if let onSelect {
        Button {
          onSelect(item.id)
        } label: {
          InboxRow(
            item: item, taskBadge: store.taskBadge(for: item), showsDisclosure: !wide)
        }
        .buttonStyle(.plain)
      } else {
        NavigationLink(value: PrototypeRoute.inbox(item.id)) {
          InboxRow(
            item: item, taskBadge: store.taskBadge(for: item), showsDisclosure: true)
        }
      }
    }
    .modifier(CollectionRowStyle(selected: item.id == selectedID))
    .accessibilityAddTraits(item.id == selectedID ? .isSelected : [])
    .accessibilityIdentifier("inbox.row.\(item.id)")
    .contextMenu { InboxStateActions(item: item) }
    .swipeActions(edge: .trailing, allowsFullSwipe: false) { InboxStateActions(item: item) }
  }
}

private struct InboxStateActions: View {
  @Environment(PrototypeStore.self) private var store
  @Environment(LocalDiagnostics.self) private var diagnostics
  let item: PrototypeInboxItem

  var body: some View {
    Button(
      item.isRead ? "inbox.markUnread" : "inbox.markRead",
      systemImage: item.isRead ? "envelope.badge" : "envelope.open"
    ) {
      if item.isRead { store.markUnread(item.id) } else { store.markRead(item.id) }
      PrototypeHaptics.selection()
      diagnostics.record(.inboxStateChanged)
    }
    .tint(PrototypeTheme.accent)
    .accessibilityIdentifier("inbox.toggleRead.\(item.id)")
    let dismissed = item.outcome == .dismissed
    Button(
      dismissed ? "inbox.restore" : "action.dismiss",
      systemImage: dismissed ? "arrow.uturn.backward" : "tray.and.arrow.down"
    ) {
      store.setInboxOutcome(dismissed ? .pending : .dismissed, id: item.id)
      PrototypeHaptics.selection()
      diagnostics.record(.inboxStateChanged)
    }
    .tint(.secondary)
    .accessibilityIdentifier("inbox.dismiss.\(item.id)")
  }
}

private struct InboxRow: View {
  let item: PrototypeInboxItem
  let taskBadge: PrototypeTaskBadge?
  var showsDisclosure = false
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.calendar) private var calendar
  @Environment(\.locale) private var locale
  @ScaledMetric(relativeTo: .caption) private var unreadColumn: CGFloat = 12
  @ScaledMetric(relativeTo: .subheadline) private var unreadDotBaseline: CGFloat = 4

  var body: some View {
    CompactRow(
      symbol: item.kind.symbol,
      symbolColor: item.isRead ? PrototypeTheme.secondaryText : PrototypeTheme.accent,
      taskBadge: taskBadge,
      showsDisclosure: showsDisclosure
    ) {
      VStack(alignment: .leading, spacing: 3) {
        titleRow
        Text(verbatim: listSummary)
          .font(.caption)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .modifier(CompactRowText(lines: 4))
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .accessibilityValue(accessibilityStatus)
  }

  @ViewBuilder private var titleRow: some View {
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 4) {
        titleText
        publicationAge
      }
    } else {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        titleText
        Spacer(minLength: 8)
        publicationAge
          .layoutPriority(1)
      }
    }
  }

  private var titleText: some View {
    let dotBaseline = unreadDotBaseline
    return HStack(alignment: .firstTextBaseline, spacing: 5) {
      Circle()
        .fill(item.isRead ? Color.clear : PrototypeTheme.accent)
        .frame(width: 7, height: 7)
        .frame(width: unreadColumn, alignment: .center)
        .alignmentGuide(.firstTextBaseline) { dimensions in
          dimensions[VerticalAlignment.center] + dotBaseline
        }
        .accessibilityHidden(true)
      Text(LocalizedStringKey(item.titleKey))
        .font(.subheadline.weight(item.isRead ? .medium : .semibold))
        .foregroundStyle(.primary)
        .modifier(CompactRowText(lines: 2))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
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

  private var listSummary: String {
    locale.appString(String.LocalizationValue(item.bodyKey))
      .replacingOccurrences(of: "**", with: "")
      .split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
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
  @Environment(\.locale) private var locale
  let itemID: String
  @Environment(PrototypeStore.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Group {
      if let item = store.inboxItem(itemID) {
        let draft = item.kind == .draft ? item.workID.flatMap { store.item($0) } : nil
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
              if item.kind != .draft {
                Label {
                  Text(item.kind.detailLabel)
                } icon: {
                  PrototypeGlyph(symbol: item.kind.symbol)
                    .frame(width: 16, height: 16)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(PrototypeTheme.secondaryText)
                .accessibilityIdentifier("inbox.detail.kind")
              }
              DetailHeading {
                Text(LocalizedStringKey(item.titleKey))
              } actions: {
                DetailChatButton(
                  route: .context(.inbox(item.id)), accessibilityID: "chat.context.inbox")
                Menu {
                  InboxStateActions(item: item)
                } label: {
                  Label("navigation.more", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                }
                .modifier(GlassControlSurface(shape: Circle(), interactive: !reduceMotion))
                .accessibilityIdentifier("inbox.detail.actions")
              }
              if let task = store.taskBadge(for: item) {
                Label {
                  Text(LocalizedStringKey(task.titleKey))
                } icon: {
                  PrototypeGlyph(symbol: task.symbol)
                    .frame(width: 16, height: 16)
                }
                .font(.subheadline)
                .foregroundStyle(PrototypeTheme.secondaryText)
              }
            }
            if let draft { DraftProperties(item: draft) }
            MarkdownProse(locale.appString(String.LocalizationValue(item.bodyKey)))
              .textSelection(.enabled)
            CitationList(sourceIDs: item.sourceIDs, contextID: item.id)
            if item.outcome == .dismissed {
              Label {
                Text("inbox.dismissed")
              } icon: {
                PrototypeGlyph(symbol: "tray.and.arrow.down")
                  .frame(width: 16, height: 16)
              }
              .font(.subheadline)
              .foregroundStyle(PrototypeTheme.secondaryText)
            } else if let draft {
              DraftSummary(item: draft, showsProperties: false)
            } else {
              contextActions(item)
            }
            if let workID = item.workID, let work = store.item(workID), work.section != .suggested {
              NavigationLink("inbox.viewWork", value: PrototypeRoute.work(workID))
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityIdentifier("inbox.work.\(item.id)")
            }
          }
          .padding(24)
          .frame(maxWidth: 680, alignment: .leading)
          .frame(maxWidth: .infinity)
        }
        .modifier(CompactDockClearance())
        .accessibilityIdentifier("inbox.detail.\(item.id)")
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
          PrototypeHaptics.success()
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("inbox.createDraft.\(item.id)")
      }
      if let id = item.workID, store.item(id)?.section == .suggested {
        Button("task.accept", systemImage: "plus") {
          store.acceptSuggestion(id)
          PrototypeHaptics.success()
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("task.accept.\(id)")
      } else if item.kind == .review, let id = item.workID, store.item(id) != nil {
        NavigationLink("inbox.review.action", value: PrototypeRoute.work(id))
          .buttonStyle(.borderedProminent)
      } else if item.kind != .task {
        Button("inbox.createTask", systemImage: "checklist") {
          store.taskFromInbox(item.id)
          PrototypeHaptics.success()
        }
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
      rate(item.id, helpful: true)
    }
    .buttonStyle(.bordered)
    .tint(item.isHelpful == true ? PrototypeTheme.accent : .secondary)
    .contentTransition(.opacity)
    .accessibilityAddTraits(item.isHelpful == true ? .isSelected : [])
    Button(
      "inbox.unhelpful",
      systemImage: item.isHelpful == false ? "hand.thumbsdown.fill" : "hand.thumbsdown"
    ) {
      rate(item.id, helpful: false)
    }
    .buttonStyle(.bordered)
    .tint(item.isHelpful == false ? PrototypeTheme.accent : .secondary)
    .contentTransition(.opacity)
    .accessibilityAddTraits(item.isHelpful == false ? .isSelected : [])
  }

  private func rate(_ id: String, helpful: Bool) {
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
      store.rate(id, helpful: helpful)
    }
    PrototypeHaptics.selection()
    announceActionFeedback("feedback.rated", locale: locale)
  }
}

extension PrototypeInboxItem.Kind {
  var symbol: String {
    switch self {
    case .draft: "bolt"
    case .finding: "chart.line.uptrend.xyaxis"
    case .review: "exclamationmark.circle"
    case .result: "checkmark.seal"
    case .task: "checkmark.circle"
    }
  }

  fileprivate var detailLabel: LocalizedStringKey {
    switch self {
    case .draft: "work.section.automations"
    case .finding: "inbox.kind.finding"
    case .review: "inbox.review.label"
    case .result: "inbox.kind.result"
    case .task: "inbox.task.label"
    }
  }
}
