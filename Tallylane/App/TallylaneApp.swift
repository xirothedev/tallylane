import SwiftUI

@main
struct TallylaneApp: App {
  var body: some Scene {
    WindowGroup {
      #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--synthetic-manual-entry") {
          SyntheticManualEntryView()
        } else {
          AppShell()
        }
      #else
        AppShell()
      #endif
    }
  }
}
