import Accessibility
import SwiftUI
import TallylanePrototype

struct DraftSummary: View {
  @Environment(\.locale) private var locale
  let item: PrototypeWorkItem
  var showsProperties = true
  var showsCitations = false
  var showsReview = true
  @Environment(PrototypeStore.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var actionFeedback: (key: String, succeeded: Bool)?

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      if showsProperties { DraftProperties(item: item) }
      if let configuration = item.automation {
        field("draft.instructions.title", Text(verbatim: configuration.instructions))
        // A data scope is shown below, with what it covers.
        if configuration.dataScope == nil {
          field("draft.scope.title", Text("automation.scope.review"))
        }
        ForEach(
          AutomationConfiguration.Action.allCases.filter { configuration.actions.contains($0) },
          id: \.self
        ) {
          Label(LocalizedStringKey($0.titleKey), systemImage: "checkmark")
            .font(.subheadline)
        }
      } else {
        field("draft.instructions.title", Text("draft.instructions.body"))
        field("draft.scope.title", Text("draft.scope.body"))
        field("draft.actions.title", Text("draft.actions.body"))
      }
      if showsCitations || item.automation?.dataScope != nil { AutomationSources(item: item) }
      if [.draft, .awaitingApproval].contains(item.status) {
        if showsReview {
          AutomationReviewQuestion(item: item)
            .padding(Metrics.margin)
            .background(PrototypeTheme.surface, in: .rect(cornerRadius: Metrics.radiusCard))
            .overlay(
              RoundedRectangle(cornerRadius: Metrics.radiusCard).stroke(PrototypeTheme.separator))
        }
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 10) { draftButtons }
          VStack(alignment: .leading, spacing: 8) { draftButtons }
        }
        if let actionFeedback {
          Label(
            LocalizedStringKey(actionFeedback.key),
            systemImage: actionFeedback.succeeded
              ? "checkmark.circle.fill" : "exclamationmark.circle"
          )
          .font(.footnote)
          .foregroundStyle(actionFeedback.succeeded ? PrototypeTheme.accent : .primary)
          .accessibilityIdentifier("draft.actionFeedback.\(item.id)")
          .transition(.opacity)
        }
      }
    }
    .onChange(of: item.status) { _, _ in actionFeedback = nil }
  }

  @ViewBuilder private var draftButtons: some View {
    DraftEditButton(item: item) {
      Label("automation.review.fields", systemImage: "slider.horizontal.3")
    }
    if item.status == .approvedDemo {
      Button("draft.run", systemImage: "play") {
        if store.mockRun(item.id) {
          let key =
            item.automation?.actions == [.showInAgent]
            ? "automation.agent.result" : "feedback.ran"
          PrototypeHaptics.success()
          showFeedback(key, succeeded: true)
        } else if let key = store.feedbackKey {
          PrototypeHaptics.error()
          showFeedback(key, succeeded: false)
        }
      }
      .buttonStyle(.bordered)
      .accessibilityIdentifier("draft.run.\(item.id)")
    }
    if [.approvedDemo, .paused].contains(item.status) {
      Button(LocalizedStringKey(item.status == .paused ? "draft.resume" : "draft.pause")) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
          store.togglePause(item.id)
        }
        if let status = store.item(item.id)?.status, status != item.status {
          PrototypeHaptics.impact()
          announceActionFeedback(status.titleKey, locale: locale)
        } else if let key = store.feedbackKey {
          PrototypeHaptics.error()
          showFeedback(key, succeeded: false)
        }
      }
      .buttonStyle(.bordered)
    }
  }

  private func showFeedback(_ key: String, succeeded: Bool) {
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
      actionFeedback = (key, succeeded)
    }
    announceActionFeedback(key, locale: locale)
  }

  private func field(_ title: LocalizedStringKey, _ body: Text) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
      body.foregroundStyle(PrototypeTheme.secondaryText)
    }
  }
}

struct DraftProperties: View {
  let item: PrototypeWorkItem

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      StatusBadge(status: item.status)
        .contentTransition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("draft.status.\(item.id)")
      Label {
        if let configuration = item.automation, configuration.timing != .existing {
          if configuration.timing == .manual {
            Text(LocalizedStringKey(configuration.timing.titleKey))
          } else {
            Text(
              configuration.date,
              format: configuration.timing == .once
                ? .dateTime.day().month().year().hour().minute()
                : .dateTime.weekday(.wide).hour().minute()
            )
            .environment(\.timeZone, TimeZone(identifier: configuration.timeZoneID) ?? .current)
          }
        } else if let schedule = item.customSchedule {
          Text(verbatim: schedule)
        } else {
          Text(LocalizedStringKey(item.scheduleKey))
        }
      } icon: {
        Image(systemName: "calendar")
      }
      .font(.caption.weight(.medium))
      .foregroundStyle(PrototypeTheme.secondaryText)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Metrics.margin)
    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
  }
}

struct DraftEditButton<LabelContent: View>: View {
  @Environment(\.locale) private var locale
  let item: PrototypeWorkItem
  @ViewBuilder var label: () -> LabelContent
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showingEditor = false
  @Namespace private var transition

  var body: some View {
    Button {
      showingEditor = true
    } label: {
      label()
    }
    .matchedTransitionSource(id: item.id, in: transition) {
      $0.clipShape(RoundedRectangle(cornerRadius: 22))
    }
    .accessibilityIdentifier("draft.edit.\(item.id)")
    .sheet(isPresented: $showingEditor) {
      let editor = DraftEditor(item: item, locale: locale)
        .composerSheetPresentation()
      if width == .compact && !reduceMotion {
        editor.navigationTransition(.zoom(sourceID: item.id, in: transition))
      } else {
        editor
      }
    }
  }
}
