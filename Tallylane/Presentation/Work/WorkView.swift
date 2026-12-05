import SwiftUI
import TallylanePrototype

struct WorkView: View {
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.prototypeWide) private var wide

  var body: some View {
    Group {
      if store.work.isEmpty {
        PrototypeStateView(scope: "work")
      } else {
        List {
          ForEach(WorkSection.allCases) { section in
            Section {
              ForEach(Array(store.items(in: section).prefix(3))) { item in
                WorkItemLink(
                  item: item, onSelect: onSelect, selectedID: selectedID, sectionSurface: true
                )
              }
              NavigationLink(value: PrototypeRoute.section(section)) {
                Label("action.seeMore", systemImage: "arrow.right")
                  .font(.subheadline.weight(.medium))
                  .foregroundStyle(PrototypeTheme.accent)
                  .frame(minHeight: 36)
              }
              .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
              .listRowSeparator(.hidden)
              .listRowBackground(PrototypeTheme.section)
              .accessibilityIdentifier("work.more.\(section.rawValue)")
            } header: {
              HStack {
                Label(LocalizedStringKey(section.titleKey), systemImage: section.symbol)
                Spacer()
                Text(store.items(in: section).count, format: .number)
                  .monospacedDigit()
              }
              .font(.caption.weight(.semibold))
              .textCase(nil)
              .accessibilityAddTraits(.isHeader)
              .listRowBackground(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
            }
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
  @Environment(\.prototypeWide) private var wide
  let itemID: String
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Group {
      if let item = store.item(itemID) {
        ScrollView {
          VStack(alignment: .leading, spacing: 24) {
            WorkItemTitle(item: item)
              .font(.title2.weight(.semibold))
              .fixedSize(horizontal: false, vertical: true)
            Text(LocalizedStringKey(item.summaryKey)).foregroundStyle(PrototypeTheme.secondaryText)
            if item.section == .automations {
              DraftSummary(item: item)
            } else {
              StatusBadge(status: item.status)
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
            Divider()
            Button("chat.context.open", systemImage: "bubble.left.and.bubble.right") {
              openContextChat(.work(item.id))
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("chat.context.work")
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
      } else {
        ContentUnavailableView(
          "detail.empty.title", systemImage: "sidebar.right",
          description: Text("detail.empty.body"))
      }
    }
    .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
    .navigationTitle("work.detail.title")
    .navigationBarTitleDisplayMode(.inline)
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
