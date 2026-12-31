#if canImport(UIKit)
  import SwiftUI
  import UIKit

  /// UIKit-backed multiline composer to avoid SwiftUI TextField(axis:.
  ///
  /// vertical) binding lag on quick dismiss (close button or interactive sheet dismissal). Commits
  /// on each unmarked text change and on end editing; does not commit/replace while marked text is
  /// active.
  struct ChatComposerTextView: UIViewRepresentable {
    @Binding var text: String
    var prompt: String
    var isFocused: FocusState<Bool>.Binding
    var onSubmit: () -> Void
    var resetToken = UUID()
    var hasMarkedText: Binding<Bool> = .constant(false)
    var identifier: String = "chat.composer"
    var onFocusChange: (Bool) -> Void = { _ in }
    /// When the composer is already expanded, measure wrapping against the compact width
    /// so a short line does not stay expanded only because the field grew wider.
    var measureWidth: CGFloat = 0
    var onLineCountChange: (Int) -> Void = { _ in }

    private static let placeholderTag = 999

    static func shouldBlockSendOrReset(hasMarkedText: Bool) -> Bool { hasMarkedText }
    static func shouldApplyExternalReset(
      isFirstResponder: Bool, tokenChanged: Bool, hasMarkedText: Bool
    ) -> Bool {
      (!isFirstResponder || tokenChanged) && !hasMarkedText
    }

    static func syncComposition(
      from view: UITextView, text: Binding<String>, hasMarkedText: Binding<Bool>
    ) {
      guard view.markedTextRange == nil else {
        if !hasMarkedText.wrappedValue { hasMarkedText.wrappedValue = true }
        return
      }
      let value = view.text ?? ""
      if text.wrappedValue != value { text.wrappedValue = value }
      // Commit the final text before a pending close or context change can run.
      if hasMarkedText.wrappedValue { hasMarkedText.wrappedValue = false }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
      context.coordinator.lastResetToken = resetToken
      let view = UITextView()
      view.delegate = context.coordinator
      view.font = UIFont.preferredFont(forTextStyle: .body)
      view.adjustsFontForContentSizeCategory = true
      view.backgroundColor = .clear
      view.isScrollEnabled = false
      view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
      view.textContainer.lineFragmentPadding = 0
      view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      view.accessibilityIdentifier = identifier
      view.accessibilityLabel = prompt
      view.returnKeyType = .send

      let placeholder = UILabel()
      placeholder.text = prompt
      placeholder.font = UIFont.preferredFont(forTextStyle: .body)
      placeholder.adjustsFontForContentSizeCategory = true
      placeholder.textColor = .placeholderText
      placeholder.numberOfLines = 1
      placeholder.lineBreakMode = .byTruncatingTail
      placeholder.translatesAutoresizingMaskIntoConstraints = false
      placeholder.isAccessibilityElement = false
      placeholder.tag = Self.placeholderTag
      view.addSubview(placeholder)
      NSLayoutConstraint.activate([
        placeholder.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
        placeholder.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -4),
        placeholder.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
      ])
      placeholder.isHidden = !text.isEmpty
      if !text.isEmpty { view.text = text }
      return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize?
    {
      guard let width = proposal.width, width > 0, let font = uiView.font else { return nil }
      let inset = uiView.textContainerInset.top + uiView.textContainerInset.bottom
      let measured = uiView.sizeThatFits(
        CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
      let maximum = max(44, (font.lineHeight * 4 + inset).rounded(.up))
      let height = min(maximum, max(44, measured.height))
      uiView.isScrollEnabled = measured.height > maximum + 1
      let lineWidth =
        context.coordinator.parent.measureWidth > 1
        ? context.coordinator.parent.measureWidth : width
      let lines = Self.lineCount(of: uiView, width: lineWidth)
      DispatchQueue.main.async {
        context.coordinator.parent.onLineCountChange(lines)
      }
      return CGSize(width: width, height: height)
    }

    static func lineCount(of view: UITextView, width: CGFloat) -> Int {
      guard let font = view.font, width > 1 else { return 1 }
      let text = view.text ?? ""
      if text.isEmpty { return 1 }
      let usable = max(1, width - view.textContainerInset.left - view.textContainerInset.right)
      let rect = (text as NSString).boundingRect(
        with: CGSize(width: usable, height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: font],
        context: nil)
      // Font leading makes a single line slightly taller than lineHeight.
      if rect.height <= font.lineHeight * 1.45 { return 1 }
      return max(1, Int((rect.height / max(font.lineHeight, 1)).rounded()))
    }

    func updateUIView(_ view: UITextView, context: Context) {
      context.coordinator.parent = self
      let tokenChanged = context.coordinator.lastResetToken != resetToken
      let markedActive = view.markedTextRange != nil
      if tokenChanged, !markedActive {
        context.coordinator.lastResetToken = resetToken
      }
      syncMarkedText(view, coordinator: context.coordinator, markedActive: markedActive)
      applyExternalText(
        view, tokenChanged: tokenChanged, markedActive: markedActive)
      refreshPlaceholder(view)
      view.accessibilityIdentifier = identifier
      view.accessibilityLabel = prompt
      applyFocus(view, context: context, tokenChanged: tokenChanged, markedActive: markedActive)
    }

    private func syncMarkedText(
      _ view: UITextView, coordinator: Coordinator, markedActive: Bool
    ) {
      guard coordinator.parent.hasMarkedText.wrappedValue != markedActive else { return }
      DispatchQueue.main.async { [weak view] in
        guard let view else { return }
        coordinator.parent.hasMarkedText.wrappedValue = view.markedTextRange != nil
      }
    }

    private func applyExternalText(
      _ view: UITextView, tokenChanged: Bool, markedActive: Bool
    ) {
      // Apply binding->view only for explicit programmatic resets (send/context switch)
      // or when not first responder. Do NOT push during normal focused typing: SwiftUI may
      // deliver stale binding updates that would overwrite active input.
      let shouldApplyExternal = Self.shouldApplyExternalReset(
        isFirstResponder: view.isFirstResponder, tokenChanged: tokenChanged,
        hasMarkedText: markedActive)
      guard shouldApplyExternal, !markedActive, view.text != text else { return }
      view.text = text
      if let placeholder = view.viewWithTag(Self.placeholderTag) as? UILabel {
        placeholder.isHidden = !((view.text ?? "").isEmpty)
      }
    }

    private func refreshPlaceholder(_ view: UITextView) {
      if let placeholder = view.viewWithTag(Self.placeholderTag) as? UILabel {
        placeholder.text = prompt
        placeholder.isHidden = !((view.text ?? "").isEmpty)
      }
    }

    private func applyFocus(
      _ view: UITextView, context: Context, tokenChanged: Bool, markedActive: Bool
    ) {
      if isFocused.wrappedValue, !view.isFirstResponder {
        view.becomeFirstResponder()
      }
      // Resign only for explicit programmatic unfocus (e.g. send sets composing=false + resetToken).
      // Avoid resigning on incidental SwiftUI updates to prevent focus/input races.
      let expectedToken = resetToken
      guard !isFocused.wrappedValue, view.isFirstResponder, tokenChanged, !markedActive else {
        return
      }
      DispatchQueue.main.async {
        guard context.coordinator.lastResetToken == expectedToken else { return }
        guard !context.coordinator.parent.isFocused.wrappedValue else { return }
        guard view.isFirstResponder else { return }
        guard view.markedTextRange == nil else { return }
        view.resignFirstResponder()
      }
    }

    static func dismantleUIView(_ uiView: UITextView, coordinator: Coordinator) {
      // Defensive commit on teardown (interactive dismiss / sheet removal).
      let value = uiView.text ?? ""
      guard uiView.markedTextRange == nil else { return }
      if coordinator.parent.text != value {
        coordinator.parent.text = value
      }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
      var parent: ChatComposerTextView
      var lastResetToken: UUID
      init(_ parent: ChatComposerTextView) {
        self.parent = parent
        self.lastResetToken = parent.resetToken
      }

      func textViewDidChange(_ textView: UITextView) {
        let value = textView.text ?? ""
        if let placeholder = textView.viewWithTag(ChatComposerTextView.placeholderTag) as? UILabel {
          placeholder.isHidden = !value.isEmpty
        }
        ChatComposerTextView.syncComposition(
          from: textView, text: parent.$text, hasMarkedText: parent.hasMarkedText)
        let width = parent.measureWidth > 1 ? parent.measureWidth : textView.bounds.width
        parent.onLineCountChange(ChatComposerTextView.lineCount(of: textView, width: width))
      }

      func textViewDidEndEditing(_ textView: UITextView) {
        ChatComposerTextView.syncComposition(
          from: textView, text: parent.$text, hasMarkedText: parent.hasMarkedText)
        reportFocus(of: textView)
        guard textView.markedTextRange == nil else { return }
        if parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = false }
      }

      func textViewDidBeginEditing(_ textView: UITextView) {
        if !parent.isFocused.wrappedValue { parent.isFocused.wrappedValue = true }
        reportFocus(of: textView)
      }

      private func reportFocus(of textView: UITextView) {
        DispatchQueue.main.async { [weak self, weak textView] in
          guard let textView else { return }
          self?.parent.onFocusChange(textView.isFirstResponder)
        }
      }

      func textView(
        _ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String
      ) -> Bool {
        if text == "\n" {
          // Submit only when there is no active marked composition.
          guard
            !ChatComposerTextView.shouldBlockSendOrReset(
              hasMarkedText: textView.markedTextRange != nil)
          else { return true }
          parent.onSubmit()
          return false
        }
        return true
      }
    }
  }
#endif
