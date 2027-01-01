import SwiftUI
import TallylanePrototype

struct WorkView: View {
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  var draftCount = 0
  var onOpenDrafts: (() -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.horizontalSizeClass) private var width
  @State private var filterStatus: PrototypeStatus?
  @State private var filterPriority: TaskProperties.Priority?
  @State private var filterAssignee: TaskProperties.Assignee?
  @State private var filterProject: UUID?
  @State private var filterLabel: String?
  @State private var dueOnly = false

  var body: some View {
    List {
      if width == .compact {
        // The iPad sidebar lists documents itself.
        NavigationLink(value: PrototypeRoute.documents) {
          CompactRow(
            symbol: AppDestination.documents.symbol, symbolColor: PrototypeTheme.secondaryText,
            showsDisclosure: true
          ) {
            Text("navigation.documents")
              .font(.subheadline.weight(.semibold))
              .modifier(CompactRowText())
          }
        }
        .modifier(CollectionRowStyle())
        .accessibilityIdentifier("navigation.documents")
      }
      if draftCount > 0, let onOpenDrafts {
        Button(action: onOpenDrafts) {
          CompactRow(
            symbol: "tray.full", symbolColor: PrototypeTheme.accent, showsDisclosure: true
          ) {
            HStack(spacing: Metrics.gap) {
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
      ForEach(visibleWork) { item in
        WorkItemLink(item: item, onSelect: onSelect, selectedID: selectedID)
      }
      if visibleWork.isEmpty && draftCount == 0 {
        Group {
          if filtering {
            ContentUnavailableView("task.filter.empty", systemImage: "line.3.horizontal.decrease")
          } else {
            PrototypeStateView(scope: "work")
          }
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
      }
    }
    .feedListStyle()
    .accessibilityIdentifier("work.content")
    .modifier(MainPageStyle(title: "navigation.work"))
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Menu {
          Section {
            filterGroupTitle("task.status")
            Picker("task.status", selection: $filterStatus) {
              Text("task.filter.any").tag(nil as PrototypeStatus?)
              ForEach(PrototypeStatus.taskOptions, id: \.self) {
                Text(LocalizedStringKey($0.titleKey)).tag(Optional($0))
              }
            }
            .sensoryFeedback(.selection, trigger: filterStatus)
          }
          Section {
            filterGroupTitle("task.priority")
            Picker("task.priority", selection: $filterPriority) {
              Text("task.filter.any").tag(nil as TaskProperties.Priority?)
              ForEach(TaskProperties.Priority.allCases, id: \.self) {
                Text(LocalizedStringKey($0.titleKey)).tag(Optional($0))
              }
            }
            .sensoryFeedback(.selection, trigger: filterPriority)
          }
          Section {
            filterGroupTitle("task.assignee")
            Picker("task.assignee", selection: $filterAssignee) {
              Text("task.filter.any").tag(nil as TaskProperties.Assignee?)
              ForEach(TaskProperties.Assignee.allCases, id: \.self) {
                Text(LocalizedStringKey($0.titleKey)).tag(Optional($0))
              }
            }
            .sensoryFeedback(.selection, trigger: filterAssignee)
          }
          if !store.projects.isEmpty {
            Section {
              filterGroupTitle("task.project")
              Picker("task.project", selection: $filterProject) {
                Text("task.filter.any").tag(nil as UUID?)
                ForEach(store.projects) { Text($0.title).tag(Optional($0.id)) }
              }
              .sensoryFeedback(.selection, trigger: filterProject)
            }
          }
          if !store.taskLabels.isEmpty {
            Section {
              filterGroupTitle("task.labels")
              Picker("task.labels", selection: $filterLabel) {
                Text("task.filter.any").tag(nil as String?)
                ForEach(store.taskLabels, id: \.self) { Text($0).tag(Optional($0)) }
              }
              .sensoryFeedback(.selection, trigger: filterLabel)
            }
          }
          Toggle("task.filter.withDueDate", isOn: $dueOnly)
            .sensoryFeedback(.selection, trigger: dueOnly)
          if filtering {
            Button("task.filter.reset") {
              filterStatus = nil
              filterPriority = nil
              filterAssignee = nil
              filterProject = nil
              filterLabel = nil
              dueOnly = false
              PrototypeHaptics.selection()
            }
          }
        } label: {
          Label(
            "task.filter",
            systemImage: filtering
              ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease")
        }
        .accessibilityIdentifier("work.filters")
      }
    }
  }

  private func filterGroupTitle(_ key: LocalizedStringKey) -> some View {
    Text(key)
      .font(.caption.weight(.semibold))
      .foregroundStyle(PrototypeTheme.secondaryText)
      .accessibilityAddTraits(.isHeader)
  }

  private var filtering: Bool {
    filterStatus != nil || filterPriority != nil || filterAssignee != nil
      || filterProject != nil || filterLabel != nil || dueOnly
  }

  private var visibleWork: [PrototypeWorkItem] {
    guard filtering else { return store.visibleWork }
    return store.visibleWork.filter { item in
      let properties = item.taskProperties
      return item.section == .tasks && (filterStatus == nil || filterStatus == item.status)
        && (filterPriority == nil || filterPriority == properties.priority)
        && (filterAssignee == nil || filterAssignee == properties.assignee)
        && (filterProject == nil || filterProject == properties.projectID)
        && (filterLabel.map { name in
          properties.labels.contains { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }
        } ?? true)
        && (!dueOnly || item.dueDate != nil)
    }
  }
}

struct WorkItemLink: View {
  let item: PrototypeWorkItem
  var onSelect: ((String) -> Void)?
  var selectedID: String?
  @Environment(\.prototypeWide) private var wide

  var body: some View {
    Group {
      if let onSelect {
        Button {
          onSelect(item.id)
        } label: {
          WorkRow(item: item, showsDisclosure: !wide)
        }
        .buttonStyle(.plain)
      } else {
        NavigationLink(value: PrototypeRoute.work(item.id)) {
          WorkRow(item: item, showsDisclosure: true)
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
    .feedListStyle()
    .modifier(CompactDockClearance())
    .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
    .navigationTitle(LocalizedStringKey(section.titleKey))
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("work.full.\(section.rawValue)")
  }
}

struct WorkDetailView: View {
  @Environment(\.locale) private var locale
  @State private var personalFailure: String?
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
          VStack(alignment: .leading, spacing: Metrics.gapSection) {
            DetailHeading {
              WorkItemTitle(item: item)
            } actions: {
              DetailChatButton(
                route: .context(.work(item.id)), accessibilityID: "chat.context.work")
              if item.section == .tasks {
                TaskActions(item: item, onFailure: reportPersonalWorkFailure) {
                  if let onDelete { onDelete() } else { dismiss() }
                }
              }
            }
            if item.section == .automations {
              DraftProperties(item: item)
              DetailChatButton(
                route: .automation(item.id), accessibilityID: "chat.automation.open",
                title: "chat.automation.open")
            } else {
              Label(LocalizedStringKey(item.status.titleKey), systemImage: item.status.symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(
                  item.status == .completed ? PrototypeTheme.success : PrototypeTheme.secondaryText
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
            if item.section == .tasks {
              let properties = item.taskProperties
              if properties.priority != .none {
                LabeledContent("task.priority") {
                  Text(LocalizedStringKey(properties.priority.titleKey))
                }
              }
              if properties.assignee != .unassigned {
                LabeledContent("task.assignee") {
                  Text(LocalizedStringKey(properties.assignee.titleKey))
                }
              }
              if let project = store.project(properties.projectID) {
                LabeledContent("task.project") {
                  NavigationLink {
                    ProjectDetail(id: project.id)
                  } label: {
                    ProjectLabel(project: project)
                  }
                }
              }
              if !properties.labels.isEmpty {
                LabeledContent("task.labels") {
                  Text(properties.labels, format: .list(type: .and))
                }
              }
              TaskDocuments(task: item, onFailure: reportPersonalWorkFailure)
            }
            if let note = item.customSummary {
              if !note.isEmpty { Text(verbatim: note).textSelection(.enabled) }
            } else if !item.summaryKey.isEmpty {
              MarkdownProse(locale.appString(String.LocalizationValue(item.summaryKey)))
            }
            if item.section == .automations {
              DraftSummary(item: item, showsProperties: false)
              AutomationHistory(automationID: item.id)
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
                  let status = withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    store.toggleTask(item.id)
                  }
                  if let status {
                    if status == .completed {
                      PrototypeHaptics.success()
                    } else {
                      PrototypeHaptics.impact()
                    }
                    announceActionFeedback(status.titleKey, locale: locale)
                  } else {
                    PrototypeHaptics.error()
                    reportPersonalWorkFailure()
                  }
                }
                .contentTransition(.opacity)
                .primaryActionStyle()
                .accessibilityIdentifier("task.toggle.\(item.id)")
              }
            }
            CitationList(sourceIDs: item.sourceIDs, contextID: item.id)
            BoundThreadList(binding: .work(item.id))
            if let origin = item.originInboxID, store.inboxItem(origin) != nil {
              NavigationLink("inbox.viewOriginal") {
                InboxDetailView(itemID: origin)
              }
              .font(.subheadline)
            }
          }
          .detailPagePadding()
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
    .personalWorkFailureAlert($personalFailure)
    .background(wide ? PrototypeTheme.page : PrototypeTheme.canvas)
    .navigationTitle("work.detail.title")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarTitleDisplayMode(.inline)
  }

  private func reportPersonalWorkFailure() {
    personalFailure = store.personalWorkFailureMessage
  }

  @ViewBuilder private func suggestionActions(_ item: PrototypeWorkItem) -> some View {
    Button("task.accept", systemImage: "plus") {
      store.acceptSuggestion(item.id)
      PrototypeHaptics.success()
    }
    .primaryActionStyle()
    .accessibilityIdentifier("task.accept.\(item.id)")
    Button("action.dismiss", role: .destructive) {
      store.dismissSuggestion(item.id)
      PrototypeHaptics.selection()
      dismiss()
    }
    .buttonStyle(.bordered)
  }
}
