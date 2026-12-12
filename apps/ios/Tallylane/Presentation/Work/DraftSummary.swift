import Accessibility
import SwiftUI
import TallylanePrototype

struct DraftSummary: View {
  let item: PrototypeWorkItem
  @Environment(PrototypeStore.self) private var store
  @State private var confirming = false
  @State private var editing = false

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      StatusBadge(status: item.status)
        .accessibilityIdentifier("draft.status.\(item.id)")
      Text("draft.instructions.title")
        .font(.subheadline.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
      Text("draft.instructions.body").foregroundStyle(PrototypeTheme.secondaryText)
      field("draft.scope.title", "draft.scope.body")
      VStack(alignment: .leading, spacing: 4) {
        Text("draft.schedule.title")
          .font(.subheadline.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
        if let schedule = item.customSchedule {
          Text(verbatim: schedule).foregroundStyle(PrototypeTheme.secondaryText)
        } else {
          Text(LocalizedStringKey(item.scheduleKey)).foregroundStyle(PrototypeTheme.secondaryText)
        }
      }
      field("draft.actions.title", "draft.actions.body")
      Text("draft.mockOnly")
        .font(.caption)
        .foregroundStyle(PrototypeTheme.secondaryText)
      ViewThatFits(in: .horizontal) {
        HStack { draftButtons }
        VStack(alignment: .leading, spacing: 12) { draftButtons }
      }
      .controlSize(.large)
    }
    .confirmationDialog("draft.confirm.title", isPresented: $confirming, titleVisibility: .visible)
    {
      Button("draft.confirm.action") { store.approve(item.id) }
        .accessibilityIdentifier("approval.confirm")
      Button("action.cancel", role: .cancel) {}
    } message: {
      Text("draft.confirm.body")
    }
    .sheet(isPresented: $editing) {
      DraftEditor(item: item)
        .presentationSizing(.form)
    }
  }

  @ViewBuilder private var draftButtons: some View {
    if [.draft, .awaitingApproval].contains(item.status) {
      Button("draft.approve", systemImage: "checkmark") { confirming = true }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("draft.approve.\(item.id)")
    }
    Button("action.edit", systemImage: "pencil") { editing = true }
      .buttonStyle(.bordered)
      .accessibilityIdentifier("draft.edit.\(item.id)")
    if item.status == .approvedDemo {
      Button("draft.run", systemImage: "play") { store.mockRun(item.id) }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("draft.run.\(item.id)")
    }
    if [.approvedDemo, .paused].contains(item.status) {
      Button(LocalizedStringKey(item.status == .paused ? "draft.resume" : "draft.pause")) {
        store.togglePause(item.id)
      }
      .buttonStyle(.bordered)
    }
  }

  private func field(_ title: LocalizedStringKey, _ body: LocalizedStringKey) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
      Text(body).foregroundStyle(PrototypeTheme.secondaryText)
    }
  }
}

struct DraftEditor: View {
  let item: PrototypeWorkItem
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var title: String
  @State private var schedule: String
  @State private var invalid = false
  @AccessibilityFocusState private var validationFocused: Bool

  init(item: PrototypeWorkItem) {
    self.item = item
    _title = State(
      initialValue: item.customTitle
        ?? Bundle.main.localizedString(
          forKey: item.titleKey, value: nil, table: nil))
    _schedule = State(
      initialValue: item.customSchedule
        ?? Bundle.main.localizedString(
          forKey: item.scheduleKey, value: nil, table: nil))
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("draft.edit.fields") {
          TextField("draft.name", text: $title, axis: .vertical)
            .accessibilityLabel(Text("draft.name"))
            .accessibilityIdentifier("draft.editor.title")
          TextField("draft.schedule.title", text: $schedule, axis: .vertical)
            .accessibilityLabel(Text("draft.schedule.title"))
            .accessibilityIdentifier("draft.editor.schedule")
        }
        Section {
          Text("draft.edit.notice")
          if invalid {
            Text("draft.validation")
              .foregroundStyle(.red)
              .accessibilityFocused($validationFocused)
          }
        }
      }
      .navigationTitle("draft.edit.title")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("action.save") {
            if store.editDraft(item.id, title: title, schedule: schedule) {
              dismiss()
            } else {
              invalid = true
              validationFocused = true
              AccessibilityNotification.Announcement(
                String(localized: "draft.validation")
              ).post()
            }
          }
          .accessibilityIdentifier("draft.editor.save")
        }
      }
    }
  }
}
