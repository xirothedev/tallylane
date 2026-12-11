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
              VStack(alignment: .leading, spacing: 3) {
                Label("entry.drafts.work.item", systemImage: "tray.full")
                  .font(.subheadline.weight(.medium))
                Text("entry.drafts.work.summary")
                  .font(.caption)
                  .foregroundStyle(PrototypeTheme.secondaryText)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .listRowBackground(PrototypeTheme.surface)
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
  var sectionSurface = false
  @Environment(\.prototypeWide) private var wide

  var body: some View {
    Group {
      if let onSelect {
        Button {
          onSelect(item.id)
        } label: {
          WorkRow(
            item: item,
            badgeBackground: sectionSurface
              ? PrototypeTheme.section : wide ? PrototypeTheme.page : PrototypeTheme.surface)
        }
        .buttonStyle(.plain)
      } else {
        NavigationLink(value: PrototypeRoute.work(item.id)) {
          WorkRow(
            item: item,
            badgeBackground: sectionSurface
              ? PrototypeTheme.section : wide ? PrototypeTheme.page : PrototypeTheme.surface)
        }
      }
    }
    .listRowBackground(
      (sectionSurface
        ? PrototypeTheme.section : wide ? PrototypeTheme.page : PrototypeTheme.surface)
        .overlay(item.id == selectedID ? PrototypeTheme.accent.opacity(0.12) : .clear)
    )
    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
    .listRowSeparator(.hidden)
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
    .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
    .navigationTitle(LocalizedStringKey(section.titleKey))
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("work.full.\(section.rawValue)")
  }
}

struct WorkDetailView: View {
  @Environment(\.openContextChat) private var openContextChat
  @Environment(\.openAutomationChat) private var openAutomationChat
  @Environment(\.prototypeWide) private var wide
  let itemID: String
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Group {
      if let item = store.item(itemID) {
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            WorkItemTitle(item: item)
              .font(.title.weight(.bold))
              .accessibilityAddTraits(.isHeader)
            PropertyChipGroup {
              PropertyChip(
                symbol: item.status.symbol,
                title: LocalizedStringKey(item.status.titleKey))
              if item.section == .automations {
                PropertyChip(
                  symbol: "calendar", title: LocalizedStringKey(item.scheduleKey))
              }
              if !item.sourceIDs.isEmpty {
                PropertyChip(symbol: "doc.text", title: "citations.title")
              }
            }
            Text(LocalizedStringKey(item.summaryKey))
              .font(.body)
              .foregroundStyle(.primary)
            if item.section == .automations {
              DraftSummary(item: item)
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
                  store.toggleTask(item.id)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("task.toggle.\(item.id)")
              }
              Text("task.mockOnly").font(.caption).foregroundStyle(PrototypeTheme.secondaryText)
            }
            DetailSectionTitle(title: "citations.title")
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
        .accessibilityIdentifier("work.detail.\(item.id)")
        .safeAreaInset(edge: .bottom, spacing: 0) {
          DetailActionBar {
            Button {
              openContextChat(.work(item.id))
            } label: {
              Image(systemName: "bubble.left.and.bubble.right")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("chat.context.open"))
            .accessibilityIdentifier("chat.context.work")
            if item.section == .automations {
              Button {
                openAutomationChat(item.id)
              } label: {
                Image(systemName: "bubble.left")
                  .frame(minWidth: 44, minHeight: 44)
                  .contentShape(Rectangle())
              }
              .accessibilityLabel(Text("chat.automation.open"))
              .accessibilityIdentifier("chat.automation.open")
            }
          }
        }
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
