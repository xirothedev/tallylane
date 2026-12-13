import SwiftUI
import TallylanePrototype

struct WorkView: View {
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  var draftCount = 0
  var onOpenDrafts: (() -> Void)?
  @Environment(PrototypeStore.self) private var store

  var body: some View {
    Group {
      if store.visibleWork.isEmpty && draftCount == 0 {
        PrototypeStateView(scope: "work")
      } else {
        List {
          if draftCount > 0, let onOpenDrafts {
            Button(action: onOpenDrafts) {
              CompactRow(symbol: "tray.full", symbolColor: PrototypeTheme.accent) {
                HStack(spacing: 8) {
                  Text("entry.drafts.work.item")
                    .font(.subheadline.weight(.semibold))
                    .modifier(CompactRowText())
                  Spacer(minLength: 0)
                  Text(draftCount, format: .number)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(PrototypeTheme.secondaryText)
                }
              }
            }
            .buttonStyle(.plain)
            .modifier(CollectionRowStyle())
            .accessibilityIdentifier("work.row.draftCompletion")
          }
          ForEach(store.visibleWork) { item in
            WorkItemLink(item: item, onSelect: onSelect, selectedID: selectedID)
          }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("work.content")
      }
    }
    .modifier(MainPageStyle(title: "navigation.work"))
  }
}

struct WorkItemLink: View {
  let item: PrototypeWorkItem
  var onSelect: ((String) -> Void)?
  var selectedID: String?

  var body: some View {
    Group {
      if let onSelect {
        Button {
          onSelect(item.id)
        } label: {
          WorkRow(item: item)
        }
        .buttonStyle(.plain)
      } else {
        NavigationLink(value: PrototypeRoute.work(item.id)) {
          WorkRow(item: item)
        }
      }
    }
    .modifier(CollectionRowStyle(selected: item.id == selectedID))
    .accessibilityAddTraits(item.id == selectedID ? .isSelected : [])
    .accessibilityIdentifier("work.row.\(item.section.rawValue).\(item.id)")
  }
}

struct WorkSectionView: View {
  let section: WorkSection
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.prototypeWide) private var wide

  var body: some View {
    List {
      ForEach(store.items(in: section)) { item in
        WorkItemLink(item: item, onSelect: onSelect, selectedID: selectedID)
      }
    }
    .overlay {
      if store.items(in: section).isEmpty { PrototypeStateView(scope: "work") }
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .modifier(CompactDockClearance())
    .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
    .navigationTitle(LocalizedStringKey(section.titleKey))
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("work.full.\(section.rawValue)")
  }
}

struct WorkDetailView: View {
  @Environment(\.prototypeWide) private var wide
  let itemID: String
  var onDelete: (() -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Group {
      if let item = store.item(itemID) {
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            DetailHeading {
              WorkItemTitle(item: item)
            } actions: {
              DetailChatButton(
                route: .context(.work(item.id)), accessibilityID: "chat.context.work")
              if item.section == .automations {
                DetailChatButton(
                  route: .automation(item.id), accessibilityID: "chat.automation.open")
              }
              if item.section == .tasks {
                TaskActions(item: item) {
                  if let onDelete { onDelete() } else { dismiss() }
                }
              }
            }
            if item.section == .automations {
              DraftProperties(item: item)
            } else {
              Label(LocalizedStringKey(item.status.titleKey), systemImage: item.status.symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(
                  item.status == .completed ? PrototypeTheme.accent : PrototypeTheme.secondaryText
                )
                .contentTransition(.opacity)
              if let dueDate = item.dueDate {
                LabeledContent("task.dueDate") {
                  Text(dueDate, format: .dateTime.day().month().year())
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("task.detail.dueDate")
              }
            }
            if let note = item.customSummary {
              if !note.isEmpty { Text(verbatim: note).textSelection(.enabled) }
            } else if !item.summaryKey.isEmpty {
              MarkdownProse(String(localized: String.LocalizationValue(item.summaryKey)))
            }
            if item.section == .automations {
              DraftSummary(item: item, showsProperties: false)
            } else {
              if item.section == .suggested {
                ViewThatFits(in: .horizontal) {
                  HStack { suggestionActions(item) }
                  VStack(alignment: .leading) { suggestionActions(item) }
                }
              } else {
                Button(
                  LocalizedStringKey(item.status == .completed ? "task.reopen" : "task.complete"),
                  systemImage: item.status == .completed ? "arrow.uturn.backward" : "checkmark"
                ) {
                  withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    store.toggleTask(item.id)
                  }
                  if let status = store.item(item.id)?.status {
                    announceActionFeedback(status.titleKey)
                  }
                }
                .contentTransition(.opacity)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("task.toggle.\(item.id)")
              }
            }
            CitationList(sourceIDs: item.sourceIDs, contextID: item.id)
            if let origin = item.originInboxID, store.inboxItem(origin) != nil {
              NavigationLink("inbox.viewOriginal", value: PrototypeRoute.inbox(origin))
                .font(.subheadline)
            }
          }
          .padding(24)
          .frame(maxWidth: 680, alignment: .leading)
          .frame(maxWidth: .infinity)
        }
        .modifier(CompactDockClearance())
        .accessibilityIdentifier("work.detail.\(item.id)")
      } else {
        ContentUnavailableView(
          "detail.empty.title", systemImage: "sidebar.right",
          description: Text("detail.empty.body"))
      }
    }
    .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
    .navigationTitle("work.detail.title")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarTitleDisplayMode(.inline)
  }

  @ViewBuilder private func suggestionActions(_ item: PrototypeWorkItem) -> some View {
    Button("task.accept", systemImage: "plus") { store.acceptSuggestion(item.id) }
      .buttonStyle(.borderedProminent)
      .accessibilityIdentifier("task.accept.\(item.id)")
    Button("action.dismiss", role: .destructive) {
      store.dismissSuggestion(item.id)
      dismiss()
    }
    .buttonStyle(.bordered)
  }
}
