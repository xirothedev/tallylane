import SwiftUI

@main
struct TallylaneApp: App {
  var body: some Scene {
    WindowGroup {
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
  }
}
