import Foundation
import XCTest

final class LocalizationCatalogTests: XCTestCase {
  private struct Catalog: Decodable {
    struct Entry: Decodable {
      struct Localization: Decodable {
        struct StringUnit: Decodable {
          let value: String
        }

        let stringUnit: StringUnit
      }

      let localizations: [String: Localization]
    }

    let sourceLanguage: String
    let strings: [String: Entry]
  }

  func testSourceCatalogHasCompleteVietnameseAndEnglishTranslations() throws {
    // The test source is four directories below the repository root.
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // PortableChecksTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // PortableChecks
      .deletingLastPathComponent()  // Tools
      .deletingLastPathComponent()  // repository root
    let catalogURL = root.appendingPathComponent("apps/ios/Tallylane/Resources/Localizable.xcstrings")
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
