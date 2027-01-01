import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  @ViewBuilder var photoControls: some View {
    if let photo {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 10) {
          Image(decorative: photo, scale: 1)
            .resizable()
            .scaledToFill()
            .frame(width: 40, height: 40)
            .clipShape(.rect(cornerRadius: 7))
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 3) {
            Text("chat.photo.preview").font(.subheadline.weight(.medium))
            Text("chat.photo.local").font(.caption).foregroundStyle(PrototypeTheme.secondaryText)
          }
          .accessibilityIdentifier("chat.photo.preview")
          Spacer(minLength: 0)
          Button(action: clearPhoto) { responseIcon("xmark") }
            .accessibilityLabel(Text("chat.attachment.remove"))
            .accessibilityIdentifier("chat.photo.remove")
        }
        if scanID != nil {
          ProgressView("chat.photo.reading").font(.footnote)
        } else if let photoReview {
          photoResult(photoReview)
        } else if !savedImageDraft {
          Button("chat.photo.read", systemImage: "text.viewfinder", action: requestPhotoRead)
            .font(.subheadline.weight(.medium))
            .frame(minHeight: 44)
            .disabled(composerHasMarkedText)
            .accessibilityIdentifier("chat.photo.read")
        }
      }
      .padding(.horizontal, 12)
      .padding(.top, 6)
    }
    if photoReview?.review == .sensitive {
      Text("chat.photo.sensitive")
        .font(.footnote)
        .padding(.horizontal, 12)
        .accessibilityIdentifier("chat.photo.sensitive")
    }
    if photoFailure {
      Text("chat.photo.failure")
        .font(.footnote)
        .foregroundStyle(PrototypeTheme.secondaryText)
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .accessibilityIdentifier("chat.photo.failure")
    }
    if savedImageDraft {
      Label("chat.photo.saved", systemImage: "checkmark.circle")
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .accessibilityIdentifier("chat.photo.saved")
    }
  }

  @ViewBuilder func photoResult(_ details: AgentPhotoReview.Details) -> some View {
    photoReviewLabel(details)
    photoResultDetails(details)
  }

  @ViewBuilder func photoReviewLabel(_ details: AgentPhotoReview.Details) -> some View {
    switch details.review {
    case .suggestion(let amount, let inflow):
      Text(photoSuggestionDescription(amount: amount, inflow: inflow))
        .font(.subheadline)
        .accessibilityIdentifier("chat.photo.suggestion")
    case .needsReview:
      Text("chat.photo.noAmount").font(.subheadline)
        .accessibilityIdentifier("chat.photo.suggestion")
    case .sensitive:
      Text("chat.photo.sensitive").font(.subheadline)
    }
  }

  func photoSuggestionDescription(amount: Int64, inflow: Bool?) -> LocalizedStringKey {
    let visibleAmount = amount.formatted(
      .currency(code: "VND").precision(.fractionLength(0)).locale(locale))
    switch inflow {
    case true?: return "chat.photo.inflow \(visibleAmount)"
    case false?: return "chat.photo.outflow \(visibleAmount)"
    case nil: return "entry.photo.amount \(visibleAmount)"
    }
  }

  @ViewBuilder func photoResultDetails(_ details: AgentPhotoReview.Details) -> some View {
    if let date = details.date {
      LabeledContent("entry.date") {
        Text(date, format: .dateTime.day().month().year().hour().minute())
      }
      .font(.footnote)
    }
    if let description = details.description {
      Text(verbatim: description).font(.footnote)
    }
    photoSaveControls(details)
  }

  @ViewBuilder func photoSaveControls(_ details: AgentPhotoReview.Details) -> some View {
    if details.review != .sensitive, let saveImageDraft {
      Toggle("chat.photo.keepPreview", isOn: $retainedPreview)
        .font(.footnote)
        .sensoryFeedback(.selection, trigger: retainedPreview)
      Button("chat.photo.save", systemImage: "doc.badge.plus") {
        savingImageDraft = true
        Task {
          defer { savingImageDraft = false }
          do {
            try await saveImageDraft(details)
          } catch {
            photoSaveFailureKey = ManualEntry.StorageError.messageKey(error)
            photoSaveFailed = true
            PrototypeHaptics.error()
            return
          }
          PrototypeHaptics.success()
          if !retainedPreview { clearPhoto() }
          photoReview = nil
          savedImageDraft = true
        }
      }
      .disabled(savingImageDraft)
      .font(.subheadline.weight(.medium))
      .frame(minHeight: 44)
      .accessibilityIdentifier("chat.photo.save")
    }
  }

  func requestPhotoRead() {
    guard !composerHasMarkedText, photo != nil, scanID == nil, photoReview == nil else { return }
    composing = false
    composerResetToken = UUID()
    photoFailure = false
    scanID = UUID()
  }

  func loadPhoto() async {
    guard let selectedPhoto else { return }
    do {
      guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
        let image = await Task.detached(
          priority: .userInitiated,
          operation: {
            AgentPhotoReview.image(from: data)
          }
        ).value
      else {
        if !Task.isCancelled { photoFailure = true }
        return
      }
      try Task.checkCancellation()
      scanID = nil
      photo = image
      photoReview = nil
      photoFailure = false
      retainedPreview = false
      savedImageDraft = false
    } catch {
      if !Task.isCancelled { photoFailure = true }
    }
  }

  func readPhoto() async {
    guard scanID != nil, let photo else { return }
    do {
      let result = try await AgentPhotoReview.readDetails(photo)
      try Task.checkCancellation()
      if result.review == .sensitive { clearPhoto() }
      photoReview = result
    } catch {
      if Task.isCancelled { return }
      photoFailure = true
    }
    scanID = nil
  }

  func clearPhoto() {
    selectedPhoto = nil
    scanID = nil
    photo = nil
    photoReview = nil
    photoFailure = false
    retainedPreview = false
    savedImageDraft = false
  }

  @ViewBuilder func responseActions(_ key: String.LocalizationValue, id: UUID) -> some View {
    HStack(spacing: 0) {
      Button {
        #if canImport(UIKit)
          UIPasteboard.general.string = MarkdownProse.plainText(locale.appString(key))
        #endif
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { copiedMessage = id }
        PrototypeHaptics.selection()
        AccessibilityNotification.Announcement(locale.appString("chat.copied")).post()
      } label: {
        responseIcon(copiedMessage == id ? "checkmark" : "document.on.document")
      }
      .accessibilityLabel(Text(copiedMessage == id ? "chat.copied" : "chat.copy"))
      .accessibilityIdentifier("chat.copy")
      reactionButton(true, id: id)
      reactionButton(false, id: id)
    }
    .buttonStyle(.plain)
    .foregroundStyle(PrototypeTheme.secondaryText)
    .task(id: copiedMessage) {
      guard copiedMessage == id else { return }
      try? await Task.sleep(for: .seconds(1))
      if !Task.isCancelled, copiedMessage == id { copiedMessage = nil }
    }
    Text("chat.disclaimer")
      .font(.caption)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityIdentifier("chat.disclaimer")
  }

  func reactionButton(_ helpful: Bool, id: UUID) -> some View {
    let selected = visibleSession?.reactions[id] == helpful
    return Button {
      store.react(helpful, to: id, automationID: automationID)
      PrototypeHaptics.selection()
    } label: {
      responseIcon(helpful ? "hand.thumbsup" : "hand.thumbsdown", filled: selected)
        .foregroundStyle(selected ? PrototypeTheme.accent : PrototypeTheme.secondaryText)
    }
    .accessibilityLabel(Text(helpful ? "inbox.helpful" : "inbox.unhelpful"))
    .accessibilityIdentifier(helpful ? "chat.helpful" : "chat.unhelpful")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  func responseIcon(_ symbol: String, filled: Bool = false) -> some View {
    PrototypeGlyph(symbol: symbol, weight: filled ? .fill : .regular)
      .frame(width: 16, height: 16)
      .frame(width: 44, height: 44)
      .contentShape(Rectangle())
  }

  func close() {
    #if DEBUG
      store.recordDraftEvent(
        "close.tap", context: String(describing: activeContext), value: editingText)
    #endif
    if composerHasMarkedText {
      pendingClose = true
      deferredNotice = locale.appString("chat.composition.pendingClose")
    } else if let onClose {
      onClose()
    } else {
      dismiss()
    }
  }

  @ViewBuilder var attachmentControls: some View {
    if let session = visibleSession, let attachment = session.attachment {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
          Label("chat.attachment.label", systemImage: "link")
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("chat.attachment")
          attachmentTitle(attachment)
            .font(.subheadline)
          Spacer(minLength: 0)
          Button {
            if let openThreadID {
              store.removeAgentThreadAttachment(id: openThreadID)
            } else if let automationID {
              store.removeAutomationAttachment(id: automationID)
            } else {
              store.removeChatAttachment()
            }
          } label: {
            responseIcon("xmark")
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text("chat.attachment.remove"))
          .disabled(composerHasMarkedText)
          .accessibilityIdentifier("chat.attachment.remove")
        }
        if let replacement = session.pendingReplacement {
          Text("chat.attachment.replacePrompt").font(.caption)
          attachmentTitle(replacement)
          ViewThatFits(in: .horizontal) {
            HStack { replacementActions }
            VStack(alignment: .leading) { replacementActions }
          }
        }
      }
      .padding(.leading, 12)
      .padding(.trailing, 4)
    }
  }

  @ViewBuilder var replacementActions: some View {
    Button("chat.attachment.replace") {
      resolveAttachment(accept: true)
      PrototypeHaptics.selection()
    }
    .disabled(composerHasMarkedText)
    .accessibilityIdentifier("chat.attachment.replace")
    Button("chat.attachment.keep") {
      resolveAttachment(accept: false)
      PrototypeHaptics.selection()
    }
    .disabled(composerHasMarkedText)
    .accessibilityIdentifier("chat.attachment.keep")
  }

  @ViewBuilder func attachmentTitle(_ context: ChatContext) -> some View {
    switch context {
    case .work(let id):
      if let item = store.item(id) {
        WorkItemTitle(item: item)
      } else {
        Text("chat.attachment.unavailable")
      }
    case .inbox(let id):
      if let item = store.inboxItem(id) {
        Text(LocalizedStringKey(item.titleKey))
      } else {
        Text("chat.attachment.unavailable")
      }
    case .general:
      Text("chat.attachment.unavailable")
    }
  }

  func applyContextSwitch(to newContext: ChatContext) {
    pendingContextSwitch = nil
    activeContext = newContext
    if newContext != .general { store.proposeChatAttachment(newContext) }
  }

  func proposeAttachment(_ context: ChatContext) -> UnifiedChatSession.AttachmentProposal {
    if let openThreadID {
      return store.proposeAgentThreadAttachment(context, id: openThreadID)
    }
    if let automationID { return store.proposeAutomationAttachment(context, id: automationID) }
    return store.proposeChatAttachment(context)
  }

  func resolveAttachment(accept: Bool) {
    if let openThreadID {
      store.resolveAgentThreadAttachmentReplacement(accept: accept, id: openThreadID)
    } else if let automationID {
      store.resolveAutomationAttachment(accept: accept, id: automationID)
    } else {
      store.resolveChatAttachmentReplacement(accept: accept)
    }
  }
}
