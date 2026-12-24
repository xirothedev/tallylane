import Foundation
import XCTest

private struct CatalogStringUnit: Decodable {
  let value: String
}

private struct CatalogLocalization: Decodable {
  let stringUnit: CatalogStringUnit
}

private struct CatalogEntry: Decodable {
  let localizations: [String: CatalogLocalization]
}

private struct Catalog: Decodable {
  let sourceLanguage: String
  let strings: [String: CatalogEntry]
}

final class LocalizationCatalogTests: XCTestCase {

  func testSourceCatalogHasCompleteVietnameseAndEnglishTranslations() throws {
    let catalogURL = RepoPaths.iosPath("Tallylane/Resources/Localizable.xcstrings")
    let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: catalogURL))

    XCTAssertEqual(catalog.sourceLanguage, "vi")
    XCTAssertFalse(catalog.strings.isEmpty)

    for (key, entry) in catalog.strings.sorted(by: { $0.key < $1.key }) {
      for language in ["vi", "en"] {
        guard let value = entry.localizations[language]?.stringUnit.value else {
          XCTFail("Missing \(language) translation for \(key)")
          continue
        }
        XCTAssertFalse(
          value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(language): \(key)")
        XCTAssertNotEqual(value, key, "\(language): \(key)")
      }
    }

    XCTAssertEqual(
      catalog.strings["navigation.work"]?.localizations["vi"]?.stringUnit.value, "Công việc")
    XCTAssertEqual(
      catalog.strings["navigation.work"]?.localizations["en"]?.stringUnit.value, "Work")
  }
}
