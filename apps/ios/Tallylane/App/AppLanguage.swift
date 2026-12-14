import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable {
  case system
  case vietnamese = "vi"
  case english = "en"

  static let preferenceKey = "app.language"
  static let preferences: UserDefaults = {
    #if DEBUG
      if let value = ProcessInfo.processInfo.environment["TALLYLANE_TEST_LANGUAGE_SUITE"],
        let id = UUID(uuidString: value),
        let suite = UserDefaults(suiteName: "dev.xirothedev.tallylane.test.language.\(id)")
      {
        return suite
      }
    #endif
    return .standard
  }()

  func locale(following systemLocale: Locale) -> Locale {
    self == .system ? systemLocale : Locale(identifier: rawValue)
  }
}

private struct AppLanguageKey: EnvironmentKey {
  static let defaultValue: Binding<AppLanguage> = .constant(.system)
}

extension EnvironmentValues {
  var appLanguage: Binding<AppLanguage> {
    get { self[AppLanguageKey.self] }
    set { self[AppLanguageKey.self] = newValue }
  }
}

extension Locale {
  // Use the view's locale for text passed to UIKit, accessibility, and search.
  func appString(_ key: String.LocalizationValue) -> String {
    String(localized: LocalizedStringResource(key, locale: self))
  }
}
