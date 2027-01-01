import GoogleSignIn
import SwiftUI

/// Requires an App account and a network connection before showing the app.
struct AccessGate<Content: View>: View {
  @ViewBuilder let content: () -> Content
  @State private var auth = AuthModel()

  var body: some View {
    Group {
      if auth.isSignedIn {
        content()
          .accessibilityHidden(!auth.isOnline)
          .overlay { if !auth.isOnline { offline } }
      } else if auth.isOnline {
        signIn
      } else {
        offline
      }
    }
    .environment(auth)
    .task(id: [auth.isOnline, auth.isSignedIn]) { await auth.resumeDeletion() }
    .onOpenURL { _ = GIDSignIn.sharedInstance.handle($0) }
    .onReceive(NotificationCenter.default.publisher(for: .appSessionEnded)) { _ in
      auth.sessionEnded()
    }
  }

  private var signIn: some View {
    VStack(spacing: 16) {
      Spacer()
      Text(verbatim: "Tallylane").font(.largeTitle.bold())
      Text("auth.intro")
        .multilineTextAlignment(.center)
        .foregroundStyle(.secondary)
      Spacer()
      if let failure = auth.failure {
        Text(failure == .notConfigured ? "auth.error.notConfigured" : "auth.error.failed")
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("auth.error")
      }
      Button {
        PrototypeHaptics.impact()
        Task { await auth.signIn() }
      } label: {
        Group {
          if auth.isSigningIn { ProgressView() } else { Text("auth.google") }
        }
        .frame(maxWidth: .infinity, minHeight: 32)
      }
      .buttonStyle(.borderedProminent)
      .disabled(auth.isSigningIn)
      .accessibilityIdentifier("auth.google")
      Text("auth.consent").font(.footnote).foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(24)
    .frame(maxWidth: 480)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PrototypeTheme.canvas)
  }

  private var offline: some View {
    ContentUnavailableView {
      Label("auth.offline.title", systemImage: "wifi.slash")
    } description: {
      Text("auth.offline.message")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(PrototypeTheme.canvas)
    .accessibilityIdentifier("auth.offline")
  }
}

/// Debug builds on the Simulator, and test runs that ask for it, open without an account.
nonisolated enum AccessGatePolicy {
  static var isRequired: Bool {
    #if DEBUG
      let process = ProcessInfo.processInfo
      if process.arguments.contains("-require-sign-in") { return true }
      if process.environment["TALLYLANE_AUTH_BYPASS"] == "1" { return false }
      #if targetEnvironment(simulator)
        return false
      #endif
    #endif
    #if !(DEBUG && targetEnvironment(simulator))
      return true
    #endif
  }
}
