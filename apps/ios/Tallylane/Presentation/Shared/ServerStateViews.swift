import Combine
import SwiftUI

struct ServerLoadingRow: View {
  var body: some View {
    HStack(spacing: 8) {
      ProgressView()
      Text("server.loading")
        .foregroundStyle(PrototypeTheme.secondaryText)
    }
  }
}

struct ServerErrorBanner: View {
  let title: LocalizedStringKey

  var body: some View {
    Label {
      Text(title)
    } icon: {
      Image(systemName: "exclamationmark.triangle")
    }
    .font(.footnote)
    .foregroundStyle(PrototypeTheme.warning)
  }
}

struct ServerCachedBanner: View {
  let title: LocalizedStringKey

  var body: some View {
    Label(title, systemImage: "wifi.slash")
      .font(.footnote)
      .foregroundStyle(PrototypeTheme.secondaryText)
  }
}

/// Shared success/selection haptic plus VoiceOver announcement for server actions.
@MainActor
enum ServerActionFeedback {
  static func success(_ announcement: String) {
    PrototypeHaptics.success()
    AccessibilityNotification.Announcement(announcement).post()
  }

  static func selection(_ announcement: String) {
    PrototypeHaptics.selection()
    AccessibilityNotification.Announcement(announcement).post()
  }

  static func failure() {
    PrototypeHaptics.error()
  }
}

private struct ServerCacheInvalidationObserver: ViewModifier {
  let action: @MainActor () -> Void

  func body(content: Content) -> some View {
    let publisher = NotificationCenter.default.publisher(for: .serverCacheDidInvalidateAll)
    return content.onReceive(publisher) { _ in
      action()
    }
  }
}

extension View {
  func onServerCacheInvalidated(perform action: @escaping @MainActor () -> Void) -> some View {
    modifier(ServerCacheInvalidationObserver(action: action))
  }
}
