import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  @ViewBuilder var chatScreen: some View {
    if embedded {
      conversationChrome()
    } else {
      NavigationStack {
        HStack(spacing: 0) {
          conversationChrome()
          if horizontalSizeClass == .regular, let presentedThreadID {
            Divider()
            ChatPlaceholderView(
              context: activeContext, automationID: automationID, threadID: presentedThreadID,
              embedded: true, onClose: { self.presentedThreadID = nil }
            )
            .id(presentedThreadID)
            .frame(minWidth: 320, idealWidth: 380, maxWidth: 440)
            .accessibilityIdentifier("chat.thread.panel")
          }
        }
      }
    }
  }

  var conversationScroll: some View {
    ScrollViewReader { proxy in
      ScrollView {
        conversationStack
      }
      .onChange(of: automationPending) { _, pending in
        if pending { proxy.scrollTo("chat.bottom", anchor: .bottom) }
      }
      .onChange(of: questionFlow != nil) { _, asking in
        if asking { proxy.scrollTo("chat.composer.questions", anchor: .bottom) }
      }
      .onChange(of: reviewDraftID) { _, id in
        if id != nil { proxy.scrollTo("chat.composer.draftReview", anchor: .bottom) }
      }
      .onChange(of: messages.count) { _, _ in
        handleMessageCountChange(proxy: proxy)
      }
      .onChange(of: deferredNotice) { _, newValue in
        guard let newValue else { return }
        AccessibilityNotification.Announcement(newValue).post()
      }
      .onChange(of: store.scenario) { _, newScenario in
        if newScenario == .failure {
          AccessibilityNotification.Announcement(
            locale.appString("chat.failed")
          ).post()
        }
      }
      .background(PrototypeTheme.canvas)
      .safeAreaInset(edge: .top, spacing: 0) {
        VStack(spacing: 0) {
          if automationID == nil { UrgentNoticeBanner() }
          pinnedThreadHeader
        }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        conversationComposerInset
      }
    }
  }

  var conversationStack: some View {
    VStack(alignment: .leading, spacing: 24) {
      conversationHeader
      conversationMessages
      conversationComponents
      conversationFooter
    }
    .padding(Metrics.margin)
    .frame(maxWidth: 660)
    .frame(maxWidth: .infinity)
  }

  func handleMessageCountChange(proxy: ScrollViewProxy) {
    if !automationPending, let last = messages.last {
      proxy.scrollTo(last.id, anchor: .top)
      if case .sampleReply = last.content {
        if !messages.dropLast().contains(where: {
          if case .sampleReply = $0.content { return true }
          return false
        }), let draft = store.item("chat-draft") {
          presentDraftReview(draft.id)
        }
        AccessibilityNotification.Announcement(
          MarkdownProse.plainText(locale.appString("chat.sampleReply"))
        ).post()
      }
    }
  }

  var conversationComposerInset: some View {
    VStack(spacing: 0) {
      if let deferredNotice {
        Text(deferredNotice)
          .font(.footnote)
          .foregroundStyle(.secondary)
          .padding(.horizontal, 16)
          .padding(.vertical, 8)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(PrototypeTheme.surface)
          .accessibilityIdentifier("chat.composition.deferredNotice")
      }
      if automationID == nil, openThreadID == nil, store.scenario != .failure, !automationMode,
        editingText.isEmpty, photo == nil, !hasComposerExtension, hasConversationContent
      {
        agentTips
      }
      composer
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: questionFlow != nil)
    .background(PrototypeTheme.canvas)
  }
}
