import AppIntents
import SwiftUI

@main
struct TallylaneApp: App {
  @State private var diagnostics = LocalDiagnostics()
  @State private var sepay = SepayAccountModel.live()
  @Environment(\.locale) private var systemLocale
  @AppStorage(AppLanguage.preferenceKey, store: AppLanguage.preferences)
  private var language: AppLanguage = .system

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
          } else if ProcessInfo.processInfo.arguments.contains("--synthetic-forecast-landing") {
            SyntheticForecastLandingView()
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
      .environment(sepay)
      .onServerCacheInvalidated { sepay.resetAfterCacheInvalidation() }
      .environment(\.appLanguage, $language)
      .environment(\.locale, language.locale(following: systemLocale))
    }
  }
}
