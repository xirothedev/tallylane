import AppIntents
import SwiftUI

@main
struct TallylaneApp: App {
  @State private var diagnostics = LocalDiagnostics()

  init() {
    TallylaneShortcuts.updateAppShortcutParameters()
    DocumentPreviewCache.clearAbandonedPreviews()
  }

  var body: some Scene {
    WindowGroup {
      Group {
        #if DEBUG
          if ProcessInfo.processInfo.arguments.contains("--synthetic-manual-entry") {
            SyntheticManualEntryView()
          } else if ProcessInfo.processInfo.arguments.contains("--synthetic-forecast") {
            SyntheticForecastPreviewView()
          } else {
            AppShell()
          }
        #else
          AppShell()
        #endif
      }
      .environment(diagnostics)
    }
  }
}
