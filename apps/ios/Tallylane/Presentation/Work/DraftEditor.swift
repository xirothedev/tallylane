import Accessibility
import SwiftUI
import TallylanePrototype

struct DraftEditor: View {
  @Environment(\.locale) var locale
  enum Field: String, CaseIterable, Identifiable {
    case title, instructions, schedule, sources, actions

    var id: Self { self }

    var label: LocalizedStringKey {
      switch self {
      case .title: "draft.name"
      case .instructions: "draft.instructions.title"
      case .schedule: "draft.schedule.title"
      case .sources: "draft.scope.title"
      case .actions: "draft.actions.title"
      }
    }

    var prompt: LocalizedStringKey {
      switch self {
      case .title: "automation.field.title.prompt"
      case .instructions: "automation.field.instructions.prompt"
      case .schedule: "automation.field.schedule.prompt"
      case .sources: "automation.field.sources.prompt"
      case .actions: "automation.field.actions.prompt"
      }
    }
  }

  let item: PrototypeWorkItem
  var onInlineClose: (() -> Void)?
  @Environment(PrototypeStore.self) var store
  @Environment(\.dismiss) var dismiss
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  let initialTitle: String
  let initialConfiguration: AutomationConfiguration
  @State var confirmingDiscard = false
  @State var title: String
  @State var configuration: AutomationConfiguration
  @State var sources: Set<String>
  let canKeepExistingSchedule: Bool
  @State var invalid = false
  @State var storageFailure: String?
  @State var saved = false
  @State var selectedField: Field?
  @FocusState var titleFocused: Bool
  @FocusState var instructionsFocused: Bool
  @AccessibilityFocusState var validationFocused: Bool

  init(item: PrototypeWorkItem, locale: Locale, onInlineClose: (() -> Void)? = nil) {
    self.item = item
    self.onInlineClose = onInlineClose
    initialTitle =
      item.customTitle
      ?? locale.appString(String.LocalizationValue(item.titleKey))
    _title = State(initialValue: initialTitle)
    canKeepExistingSchedule =
      item.automation?.timing == .existing
      || (item.automation == nil
        && (item.customSchedule != nil || item.scheduleKey != "draft.schedule.missing"))
    initialConfiguration =
      item.automation
      ?? .init(
        instructions: locale.appString("draft.instructions.body"),
        timing: canKeepExistingSchedule ? .existing : .manual,
        date: .now.addingTimeInterval(3600), actions: [.notifyInbox])
    _configuration = State(initialValue: initialConfiguration)
    _sources = State(initialValue: Set(item.sourceIDs))
  }

  var body: some View {
    Group {
      if let onInlineClose {
        inlineEditor(close: onInlineClose)
      } else {
        sheetEditor
      }
    }
    .personalWorkFailureAlert($storageFailure)
    .task(id: saved) {
      guard saved else { return }
      try? await Task.sleep(for: .milliseconds(850))
      guard !Task.isCancelled else { return }
      if let onInlineClose { onInlineClose() } else { dismiss() }
    }
  }
}
