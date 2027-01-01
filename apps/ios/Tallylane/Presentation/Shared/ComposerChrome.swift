import SwiftUI
import TallylanePrototype
import UIKit

/// Gives up the keyboard now, outside a view update.
///
/// Disabling or removing a focused text editor makes SwiftUI do it while it updates the view, which
/// can leave the app in an endless cycle.
@MainActor func resignKeyboard() {
  UIApplication.shared.sendAction(
    #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

extension View {
  func composerToolbar<Confirmation: View>(
    _ title: LocalizedStringKey, cancellationID: String = "composer.cancel",
    onCancel: @escaping () -> Void, @ViewBuilder confirmation: () -> Confirmation
  ) -> some View {
    let action = confirmation()
    return navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.cancel", systemImage: "xmark", action: onCancel)
            .labelStyle(.iconOnly)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier(cancellationID)
        }
        ToolbarItem(placement: .confirmationAction) { action }
      }
      .accessibilityAction(.escape, onCancel)
  }

  func personalWorkFailureAlert(_ message: Binding<String?>) -> some View {
    alert(
      "personal.error.action",
      isPresented: Binding(
        get: { message.wrappedValue != nil },
        set: { if !$0 { message.wrappedValue = nil } }
      )
    ) {
      Button("action.close", role: .cancel) {}
    } message: {
      Text(LocalizedStringKey(message.wrappedValue ?? "personal.error.save"))
    }
  }

  /// Reports a write refused after its view had already shown success.
  func refusedWriteAlert(_ store: PrototypeStore) -> some View {
    modifier(RefusedWriteAlert(store: store))
  }

  func composerSheetPresentation() -> some View {
    modifier(ComposerSheetPresentation())
  }

  func composerDiscardConfirmation(
    _ isPresented: Binding<Bool>, onDiscard: @escaping () -> Void
  ) -> some View {
    alert("composer.discard.title", isPresented: isPresented) {
      Button("composer.discard", role: .destructive) {
        PrototypeHaptics.warning()
        onDiscard()
      }
      Button("composer.keepEditing", role: .cancel) {}
    }
  }

  func confirmSheetDiscard(
    when dirty: Bool, blocked: Bool = false, onAttempt: @escaping () -> Void
  ) -> some View {
    interactiveDismissDisabled(dirty || blocked)
      .background(SheetDismissObserver(dirty: dirty, blocked: blocked, onAttempt: onAttempt))
  }
}

extension PrototypeStore {
  var personalWorkFailureMessage: String {
    guard let feedbackKey, feedbackKey.hasPrefix("personal.error.") else {
      return "personal.error.save"
    }
    return feedbackKey
  }
}

private struct ComposerSheetPresentation: ViewModifier {
  @Environment(\.horizontalSizeClass) private var width

  func body(content: Content) -> some View {
    Group {
      if width == .compact {
        content.presentationDetents([.large])
      } else {
        content.presentationSizing(.form)
      }
    }
    .presentationDragIndicator(.visible)
  }
}

struct ComposerToolStrip<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var dynamicType
  @ViewBuilder let content: () -> Content

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 6) { content() }
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .frame(minHeight: 48)
        .foregroundStyle(.primary)
    }
    .defaultScrollAnchor(.leading)
    .scrollIndicators(dynamicType.isAccessibilitySize ? .visible : .hidden)
    .modifier(GlassControlSurface(shape: Capsule(), interactive: false, compactControls: false))
    .buttonStyle(ComposerToolButtonStyle())
    .padding(.horizontal, 12)
    .padding(.vertical, 5)
    .accessibilityElement(children: .contain)
  }
}

struct ComposerToolButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
      .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.45)
  }
}

private struct SheetDismissObserver: UIViewControllerRepresentable {
  let dirty: Bool
  let blocked: Bool
  let onAttempt: () -> Void

  func makeUIViewController(context: Context) -> Observer {
    let controller = Observer()
    controller.view.isUserInteractionEnabled = false
    return controller
  }

  func updateUIViewController(_ observer: Observer, context: Context) {
    observer.dirty = dirty
    observer.blocked = blocked
    observer.onAttempt = onAttempt
    observer.connect()
    Task { @MainActor [weak observer] in observer?.connect() }
  }

  static func dismantleUIViewController(_ observer: Observer, coordinator: Void) {
    observer.disconnect()
  }

  final class Observer: UIViewController, UIAdaptivePresentationControllerDelegate {
    var dirty = false
    var blocked = false
    var onAttempt: (() -> Void)?
    private weak var presentation: UIPresentationController?
    private weak var upstream: (any UIAdaptivePresentationControllerDelegate)?

    override func didMove(toParent parent: UIViewController?) {
      super.didMove(toParent: parent)
      if parent != nil { connect() }
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      connect()
    }

    func connect() {
      var candidate = parent
      while let controller = candidate {
        if let next = controller.presentationController,
          next.presentedViewController.presentingViewController != nil
        {
          if next.delegate !== self {
            disconnect()
            presentation = next
            upstream = next.delegate
            next.delegate = self
          }
          return
        }
        candidate = controller.parent
      }
    }

    func disconnect() {
      if presentation?.delegate === self { presentation?.delegate = upstream }
      presentation = nil
      upstream = nil
    }

    func presentationControllerShouldDismiss(_ presentationController: UIPresentationController)
      -> Bool
    {
      !dirty && !blocked
        && (upstream?.presentationControllerShouldDismiss?(presentationController) ?? true)
    }

    func presentationControllerDidAttemptToDismiss(
      _ presentationController: UIPresentationController
    ) {
      if dirty && !blocked {
        Task { @MainActor [weak self] in self?.onAttempt?() }
      } else {
        upstream?.presentationControllerDidAttemptToDismiss?(presentationController)
      }
    }

    func presentationControllerWillDismiss(_ presentationController: UIPresentationController) {
      upstream?.presentationControllerWillDismiss?(presentationController)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
      upstream?.presentationControllerDidDismiss?(presentationController)
    }
  }
}

private struct RefusedWriteAlert: ViewModifier {
  let store: PrototypeStore
  @State private var message: String?

  func body(content: Content) -> some View {
    content
      .onChange(of: store.refusedWrites) { _, _ in message = store.personalWorkFailureMessage }
      .personalWorkFailureAlert($message)
  }
}
