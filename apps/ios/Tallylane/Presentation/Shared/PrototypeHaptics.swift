import UIKit

/// Light system haptics for selection and completed actions.
///
/// UIKit already honors the user's System Haptics setting.
@MainActor
enum PrototypeHaptics {
  static func selection() {
    UISelectionFeedbackGenerator().selectionChanged()
  }

  static func impact() {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
  }

  static func success() {
    UINotificationFeedbackGenerator().notificationOccurred(.success)
  }

  static func warning() {
    UINotificationFeedbackGenerator().notificationOccurred(.warning)
  }

  static func error() {
    UINotificationFeedbackGenerator().notificationOccurred(.error)
  }
}
