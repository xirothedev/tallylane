import XCTest

@testable import Tallylane

final class LocalizationTests: XCTestCase {
  func testPrivacyManifestDeclaresAppOwnedDefaultsUse() throws {
    let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    let data = try Data(contentsOf: url)
    let root = try XCTUnwrap(
      PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    let entries = try XCTUnwrap(root["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
    let defaults = try XCTUnwrap(
      entries.first {
        $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults"
      })
    XCTAssertEqual(defaults["NSPrivacyAccessedAPITypeReasons"] as? [String], ["CA92.1"])
  }

  func testVietnameseIsTheDevelopmentLanguage() {
    XCTAssertEqual(Bundle.main.developmentLocalization, "vi")
  }

  @MainActor
  func testAppLanguageLocalizesStringsForUIKitAndSearch() {
    let deviceLocale = Locale(identifier: "fr_FR")
    let vietnamese = AppLanguage.vietnamese.locale(following: deviceLocale)
    let english = AppLanguage.english.locale(following: deviceLocale)

    XCTAssertEqual(vietnamese.appString("navigation.work"), "Công việc")
    XCTAssertEqual(english.appString("navigation.work"), "Work")
    XCTAssertEqual(vietnamese.appString("fixture.rent.title"), "Theo dõi tiền thuê nhà")
    XCTAssertEqual(english.appString("fixture.rent.title"), "Track rent spending")
    XCTAssertEqual(AppLanguage.system.locale(following: deviceLocale), deviceLocale)
  }

  func testBothLanguagesHaveTheSameCompleteCatalog() throws {
    let vietnamese = try catalog(for: "vi")
    let english = try catalog(for: "en")

    XCTAssertFalse(vietnamese.isEmpty)
    XCTAssertEqual(Set(vietnamese.keys), Set(english.keys))
    for catalog in [vietnamese, english] {
      for (key, value) in catalog {
        XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
        XCTAssertNotEqual(value, key, key)
      }
    }
    XCTAssertEqual(vietnamese["navigation.work"], "Công việc")
    XCTAssertEqual(english["navigation.work"], "Work")
    XCTAssertEqual(vietnamese["inbox.age.day"], "ngày trước")
    XCTAssertEqual(vietnamese["inbox.age.days"], "ngày trước")
    XCTAssertEqual(english["inbox.age.day"], "day ago")
    XCTAssertEqual(english["inbox.age.days"], "days ago")
    XCTAssertEqual(vietnamese["inbox.task.inProgress"], "Công việc đang thực hiện")
    XCTAssertEqual(english["inbox.task.inProgress"], "Task in progress")
    XCTAssertEqual(vietnamese["entry.direction.inflow"], "Tiền vào")
    XCTAssertEqual(english["entry.direction.inflow"], "Inflow")
    XCTAssertEqual(english["entry.save.synthetic"], "Accept test entry")
    XCTAssertEqual(vietnamese["entry.note"], "Ghi chú")
    XCTAssertEqual(english["entry.note"], "Note")
    XCTAssertEqual(english["entry.amount.required"], "Amount, required")
    XCTAssertEqual(vietnamese["entry.status.selected"], "Đã chọn")
    XCTAssertEqual(english["entry.status.selected"], "Selected")
    XCTAssertEqual(vietnamese["entry.status.suggested"], "Gợi ý, chưa xác nhận")
    XCTAssertEqual(english["entry.status.suggested"], "Suggested, not yet confirmed")
    XCTAssertEqual(vietnamese["entry.toolbar.edit"], "Sửa")
    XCTAssertEqual(english["entry.toolbar.edit"], "Edit")
    XCTAssertEqual(vietnamese["entry.toolbar.accept"], "Chấp nhận")
    XCTAssertEqual(english["entry.toolbar.accept"], "Accept")
  }

  func testAppShortcutPhrasesHaveEnglishAndVietnameseResources() throws {
    let pattern = "Kiểm tra thông báo mẫu trong ${applicationName}"
    XCTAssertEqual(try catalog(for: "vi", named: "AppShortcuts")[pattern], pattern)
    XCTAssertEqual(
      try catalog(for: "en", named: "AppShortcuts")[pattern],
      "Test a sample alert in ${applicationName}")
  }

  private func catalog(for language: String, named name: String = "Localizable") throws
    -> [String: String]
  {
    let url = try XCTUnwrap(
      Bundle.main.url(
        forResource: name,
        withExtension: "strings",
        subdirectory: nil,
        localization: language
      )
    )
    let data = try Data(contentsOf: url)
    let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
    return try XCTUnwrap(plist as? [String: String])
  }
}
