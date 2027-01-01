import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  @ViewBuilder var conversationHeader: some View {
    Text("demo.notice.body")
      .font(.caption)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .accessibilityFocused($panelFocused)
      .accessibilityIdentifier("chat.prototype.notice")
    if openThreadID == nil, let automationID, let item = store.item(automationID) {
      WorkItemTitle(item: item)
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
    }
    if openThreadID == nil {
      Button("chat.threads.list") { showsThreadList = true }
        .font(.subheadline.weight(.medium))
        .frame(minHeight: 44)
        .disabled(composerHasMarkedText)
        .accessibilityIdentifier("chat.threads.open")
    }
    queuedTriggers
    #if DEBUG && targetEnvironment(simulator)
      if automationID == nil, store.showsDebugMenu {
        Button(
          "chat.codeSample.run", systemImage: "chevron.left.forwardslash.chevron.right"
        ) {
          _ = store.runCodeModeSample()
        }
        .disabled(composerHasMarkedText || store.scenario == .failure)
        .accessibilityIdentifier("chat.codeSample.run")
      }
    #endif
    if openThreadID == nil, !hasConversationContent {
      emptyConversation
    }
  }

  @ViewBuilder var pinnedThreadHeader: some View {
    if let openThreadID, let thread = store.agentThread(openThreadID) {
      HStack(alignment: .top, spacing: 4) {
        Button("chat.thread.back", systemImage: "chevron.left", action: closeThread)
          .labelStyle(.iconOnly)
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
          .disabled(composerHasMarkedText)
          .accessibilityIdentifier("chat.thread.back")
        VStack(alignment: .leading, spacing: 4) {
          Text(verbatim: thread.title)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
          Text(threadStatusKey(thread.status))
            .font(.caption)
            .foregroundStyle(PrototypeTheme.secondaryText)
          boundItemChips(thread)
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.canvas)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.thread.header")
    }
  }

  @ViewBuilder var queuedTriggers: some View {
    if automationID == nil, !store.queuedMainTriggers.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text("chat.queue.waiting").font(.caption.weight(.semibold))
        ForEach(store.queuedMainTriggers, id: \.id) { trigger in
          queuedTriggerRow(trigger)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Metrics.margin)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
    }
  }

  @ViewBuilder func queuedTriggerRow(_ trigger: ConversationQueue.Item) -> some View {
    if let item = store.inboxForMainTrigger(id: trigger.id) {
      Button {
        openTriggerInbox(trigger.id)
      } label: {
        Text(LocalizedStringKey(item.titleKey))
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      }
      .disabled(composerHasMarkedText)
      .accessibilityIdentifier("chat.queue.item.\(trigger.id)")
    } else if store.mainTriggerHasInbox(id: trigger.id) {
      Text("chat.attachment.unavailable").foregroundStyle(.secondary)
    } else {
      Text("chat.queue.agentOnly").foregroundStyle(.secondary)
    }
  }

  var emptyConversation: some View {
    VStack(spacing: 18) {
      PrototypeGlyph(symbol: AppDestination.chat.symbol)
        .frame(width: 34, height: 34)
        .foregroundStyle(PrototypeTheme.accent)
        .accessibilityHidden(true)
      Text(
        LocalizedStringKey(
          automationID == nil ? "chat.empty.title" : "chat.automation.empty.title")
      )
      .font(.title2.weight(.semibold))
      .accessibilityAddTraits(.isHeader)
      Text(
        LocalizedStringKey(
          automationID == nil ? "chat.empty.message" : "chat.automation.empty.message")
      )
      .foregroundStyle(PrototypeTheme.secondaryText)
      emptyConversationAction
      if automationID == nil {
        welcomeCard
      }
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity)
    .padding(.vertical, 32)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("chat.empty")
  }

  @ViewBuilder var emptyConversationAction: some View {
    if let automationID {
      Button {
        _ = store.sendAutomation(
          locale.appString("chat.automation.samplePrompt"), id: automationID)
      } label: {
        Text("chat.automation.samplePrompt").frame(minHeight: 44)
      }
      .buttonStyle(.bordered)
      .disabled(composerHasMarkedText || !editingText.isEmpty || !attachmentIsReady)
      .accessibilityIdentifier("chat.automation.samplePrompt")
    } else {
      Button {
        _ = store.send(locale.appString("chat.samplePrompt"))
      } label: {
        Text("chat.sample.try")
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
      .font(.footnote)
      .disabled(composerHasMarkedText || !editingText.isEmpty || !attachmentIsReady)
      .accessibilityIdentifier("chat.samplePrompt")
    }
  }

  @ViewBuilder var conversationFooter: some View {
    if store.scenario == .failure {
      VStack(alignment: .leading, spacing: 12) {
        Label("chat.failed", systemImage: "exclamationmark.triangle")
        Button("action.retry") { store.load(.samples) }
          .accessibilityIdentifier("chat.retry")
      }
    }
    if let automationStage {
      HStack(spacing: 10) {
        ProgressView().accessibilityHidden(true)
        Text(automationStage).contentTransition(.opacity)
      }
      .font(.subheadline)
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("chat.automation.progress")
    }
    if let retryAutomationInput, !automationPending {
      Button("action.retry") {
        startAutomationRequest(
          retryAutomationInput, showMessage: false, revisionID: revisingAutomationID)
      }
      .accessibilityIdentifier("chat.automation.retry")
    }
    Color.clear.frame(height: 1).id("chat.bottom")
  }
}
