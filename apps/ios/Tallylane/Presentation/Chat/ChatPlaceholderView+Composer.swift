import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  var canSend: Bool {
    !composerHasMarkedText && !automationPending && !sending
      && attachmentIsReady
      && !input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  @ViewBuilder var composerExtension: some View {
    if let mention = activeMention {
      ChatMentionPicker(
        current: automationID.map { .work($0) } ?? activeContext, search: mention.search
      ) { selected in
        guard !composerHasMarkedText, proposeAttachment(selected) != .invalid else { return }
        input.wrappedValue = mention.draftWithoutMention
        showsAttachmentPicker = false
        composerResetToken = UUID()
      }
    } else if showsAttachmentPicker, !composerHasMarkedText {
      ChatMentionPicker(
        current: automationID.map { .work($0) } ?? activeContext, search: ""
      ) { selected in
        guard !composerHasMarkedText, proposeAttachment(selected) != .invalid else { return }
        showsAttachmentPicker = false
      }
    }
  }

  @ViewBuilder func reviewDraftButton(_ draft: PrototypeWorkItem) -> some View {
    if [.draft, .awaitingApproval].contains(draft.status) {
      Button("automation.review.open", systemImage: "questionmark.bubble") {
        presentDraftReview(draft.id)
      }
      .font(.subheadline.weight(.medium))
      .disabled(composerHasMarkedText || automationMode || automationPending || questionFlow != nil)
      .accessibilityIdentifier("draft.review.open.\(draft.id)")
    }
  }

  func presentDraftReview(_ id: String) {
    guard !composerHasMarkedText else { return }
    composing = false
    composerResetToken = UUID()
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
      showsAttachmentPicker = false
      if reviewDraftID != id {
        automationError = nil
        retryAutomationInput = nil
        revisingAutomationID = nil
      }
      reviewDraftID = id
    }
  }

  enum Tip: String, CaseIterable, Identifiable {
    case recurring, spending, uncategorized
    var id: String { rawValue }

    var key: String.LocalizationValue {
      switch self {
      case .recurring: "chat.samplePrompt"
      case .spending: "chat.tip.spending"
      case .uncategorized: "chat.tip.uncategorized"
      }
    }

    var symbol: String {
      switch self {
      case .recurring: "repeat"
      case .spending: "chart.bar.xaxis"
      case .uncategorized: "tag"
      }
    }

    func matches(_ prompt: String) -> Bool {
      let terms: [String]
      switch self {
      case .recurring: terms = ["automation", "recurring", "tu dong hoa", "dinh ky", "moi tuan"]
      case .spending: terms = ["spending", "how much", "chi tieu", "chi bao nhieu"]
      case .uncategorized:
        terms = ["uncategorized", "missing a category", "thieu danh muc", "chua co danh muc"]
      }
      return terms.contains(where: { prompt.contains($0) })
    }
  }

  var agentTips: some View {
    let recentPrompts = messages.suffix(32).compactMap { message -> String? in
      guard case .user(let prompt) = message.content else { return nil }
      return prompt.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        .replacingOccurrences(of: "đ", with: "d")
    }
    let scores = Tip.allCases.map { tip in
      let score = tip.rawValue == preferredTip ? 33 : recentPrompts.filter(tip.matches).count
      return (tip: tip, score: score)
    }
    let tips = scores.sorted { $0.score > $1.score }.map(\.tip)
    return ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(tips) { tip in
          Button {
            let prompt = locale.appString(tip.key)
            input.wrappedValue = prompt
            if tip == .recurring { beginAutomation() }
            composerResetToken = UUID()
            composing = true
          } label: {
            Label(locale.appString(tip.key), systemImage: tip.symbol)
              .font(.footnote.weight(.medium))
              .lineLimit(1)
              .padding(.horizontal, 12)
              .frame(minHeight: 44)
              .background(PrototypeTheme.raised, in: Capsule())
              .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .contextMenu {
            if preferredTip == tip.rawValue {
              Button("chat.tip.forget", systemImage: "pin.slash") {
                preferredTip = ""
                PrototypeHaptics.selection()
              }
            } else {
              Button("chat.tip.remember", systemImage: "pin") {
                preferredTip = tip.rawValue
                PrototypeHaptics.selection()
              }
            }
          }
          .accessibilityIdentifier("chat.tip.\(tip.id)")
        }
      }
      .padding(.horizontal, 16)
    }
    .scrollIndicators(.hidden)
    .padding(.bottom, 4)
    .disabled(composerHasMarkedText || !attachmentIsReady)
  }

  var composer: some View {
    let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    return VStack(spacing: 0) {
      composerExtension
      if hasComposerExtension {
        Divider().padding(.horizontal, 12)
      }
      composerInput
    }
    .padding(4)
    .modifier(GlassControlSurface(shape: shape, interactive: false))
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
    .frame(maxWidth: 660)
    .frame(maxWidth: .infinity)
  }

  func toggleContextPicker() {
    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
      showsAttachmentPicker.toggle()
    }
  }

  var showsKeyboardTools: Bool {
    #if canImport(UIKit)
      let focused = nativeComposerFocused
    #else
      let focused = composing
    #endif
    return focused && !showsAttachmentPicker && !automationPending
  }

  var attachmentMenu: some View {
    Menu {
      Button(photo == nil ? "chat.photo.add" : "chat.photo.replace", systemImage: "photo") {
        selectingPhoto = true
      }
      .accessibilityIdentifier("chat.attachment.photo")
      Button("chat.plus.file", systemImage: "doc") { selectingFile = true }
        .accessibilityIdentifier("chat.plus.file")
      Divider()
      Button("chat.attachment.addContext", systemImage: "link", action: toggleContextPicker)
        .accessibilityIdentifier("chat.attachment.context")
      Button("chat.plus.connectors", systemImage: "link.badge.plus") { showsConnectors = true }
        .accessibilityIdentifier("chat.plus.connectors")
      Button("chat.plus.skills", systemImage: "sparkles") { showsSkills = true }
        .accessibilityIdentifier("chat.plus.skills")
      Button("chat.plus.automation", systemImage: "bolt") {
        beginAutomation()
      }
      .accessibilityIdentifier("chat.plus.automation")
      if automationMode, CloudAutomationConfiguration.isAvailable {
        Button("automation.cloud.use", systemImage: "cloud") {
          let instruction = editingText.trimmingCharacters(in: .whitespacesAndNewlines)
          if instruction.isEmpty {
            automationError = "automation.prompt"
          } else {
            presentCloudDraft(instruction)
          }
        }
        .accessibilityIdentifier("chat.automation.cloud")
      }
    } label: {
      Image(systemName: "plus")
        .font(.system(size: 16, weight: .semibold))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(PrototypeTheme.secondaryText)
    .disabled(composerHasMarkedText)
    .accessibilityLabel(Text("chat.plus.menu"))
    .accessibilityIdentifier("chat.attachment.add")
  }

  var composerInput: some View {
    VStack(spacing: 0) {
      if let automationError {
        Text(automationError).font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .padding(10)
          .accessibilityIdentifier("chat.automation.error")
      }
      attachmentControls
      automationModeChip
      photoControls
      fileControls
      composerEditor
        .padding(.trailing, automationMode && !automationPending ? 0 : 4)
    }
  }

  var composerEditor: some View {
    let stacked = composerExpanded || (automationMode && !automationPending)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .bottom, spacing: 2) {
        if !stacked { attachmentMenu }
        composerTextField
        if !stacked { composerTrailingControls }
      }
      if stacked {
        HStack(spacing: 2) {
          attachmentMenu
          Spacer(minLength: 0)
          composerTrailingControls
        }
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: stacked)
    .onGeometryChange(for: CGFloat.self) {
      $0.size.width
    } action: { width in
      if width > 0 { composerEditorWidth = width }
    }
  }

  /// Width the text has while attachment and keyboard controls share the first row.
  ///
  /// Wrapping is always measured against this width so a short draft does not stay
  /// expanded only because the field became wider.
  var compactComposerTextWidth: CGFloat {
    var reserved: CGFloat = 44
    if showsKeyboardTools { reserved += 44 }
    guard composerEditorWidth > reserved + 48 else { return 0 }
    return composerEditorWidth - reserved - 8
  }

  var composerIdentifier: String {
    openThreadID == nil && threadID == nil ? "chat.composer" : "chat.thread.composer"
  }

  var composerTextField: some View {
    Group {
      #if canImport(UIKit)
        ChatComposerTextView(
          text: input,
          prompt: locale.appString(composerPrompt),
          isFocused: $composing,
          onSubmit: send,
          resetToken: composerResetToken,
          hasMarkedText: Binding(
            get: { composerHasMarkedText },
            set: {
              composerHasMarkedText = $0
              store.setChatCompositionActive($0)
            }
          ),
          identifier: composerIdentifier,
          onFocusChange: { nativeComposerFocused = $0 },
          measureWidth: compactComposerTextWidth,
          onLineCountChange: updateComposerExpansion
        )
        .frame(minHeight: 44)
      #else
        TextField(locale.appString(composerPrompt), text: input, axis: .vertical)
          .lineLimit(1...4)
          .focused($composing)
          .submitLabel(.send)
          .onSubmit(send)
          .accessibilityIdentifier(composerIdentifier)
      #endif
    }
  }

  @ViewBuilder var composerTrailingControls: some View {
    if showsKeyboardTools {
      Button("composer.keyboard.hide", systemImage: "keyboard.chevron.compact.down") {
        composing = false
        composerResetToken = UUID()
      }
      .labelStyle(.iconOnly)
      .buttonStyle(ComposerToolButtonStyle())
      .accessibilityIdentifier("chat.keyboard.dismiss")
      .disabled(composerHasMarkedText)
    }
  }

  @ViewBuilder var automationModeChip: some View {
    if automationMode && !automationPending {
      HStack(spacing: 8) {
        Label("chat.automation.mode", systemImage: "bolt")
          .font(.subheadline)
        Spacer(minLength: 0)
        Button {
          cancelAutomationIntake()
        } label: {
          responseIcon("xmark")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("automation.cancelIntake"))
        .disabled(composerHasMarkedText)
        .accessibilityIdentifier("chat.automation.cancel")
      }
      .padding(.leading, 12)
      .padding(.trailing, 4)
      .accessibilityIdentifier("chat.automation.mode")
    }
  }

  func updateComposerExpansion(_ lines: Int) {
    let multiline = input.wrappedValue.contains("\n") || lines > 1
    if composerExpanded != multiline { composerExpanded = multiline }
  }
}
