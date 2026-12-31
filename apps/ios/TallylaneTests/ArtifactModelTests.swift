import Foundation
import XCTest

@testable import TallylanePrototype

@MainActor
final class ArtifactModelTests: XCTestCase {
  func testLegacyDocumentSnapshotDecodesAsDocumentArtifactWithOneTab() throws {
    let id = UUID()
    let updated = Date(timeIntervalSinceReferenceDate: 100)
    let legacy: [String: Any] = [
      "id": id.uuidString,
      "title": "Ghi chú cũ",
      "body": "Nội dung cũ",
      "updatedAt": updated,
      "attachments": [],
      "linkedDocumentIDs": [],
    ]
    let data = try PropertyListSerialization.data(
      fromPropertyList: legacy, format: .binary, options: 0)
    let artifact = try PropertyListDecoder().decode(PersonalDocument.self, from: data)
    XCTAssertEqual(artifact.id, id)
    XCTAssertEqual(artifact.kind, .document)
    XCTAssertEqual(artifact.summary, "")
    XCTAssertEqual(artifact.tabs.count, 1)
    XCTAssertEqual(artifact.tabs[0].body, "Nội dung cũ")
    XCTAssertEqual(artifact.body, "Nội dung cũ")
    XCTAssertEqual(artifact.createdAt, updated)
    XCTAssertTrue(artifact.matchesSearch("cũ"))
  }

  func testNewKindsKeepStarterContentAndSearchTabBodies() throws {
    var sheet = PersonalDocument(kind: .sheet)
    sheet.title = "Bảng chi"
    XCTAssertTrue(sheet.body.contains("Column A"))
    sheet.tabs.append(ArtifactTab(title: "Tháng 12", body: "Thuê nhà,12000000"))
    XCTAssertTrue(sheet.matchesSearch("Thuê nhà"))
    let encoded = try PropertyListEncoder().encode(sheet)
    let decoded = try PropertyListDecoder().decode(PersonalDocument.self, from: encoded)
    XCTAssertEqual(decoded.kind, .sheet)
    XCTAssertEqual(decoded.tabs.count, 2)
    XCTAssertEqual(decoded.body(forTab: decoded.tabs[1].id), "Thuê nhà,12000000")
  }

  func testSavingALegacyDocumentPersistsNormalizedTabs() async throws {
    let store = PrototypeStore()
    var document = PersonalDocument()
    document.title = "Legacy save"
    document.body = "Keep this body"
    document.tabs = []
    let saved = await store.saveDocument(document)
    XCTAssertTrue(saved)
    let stored = try XCTUnwrap(store.document(document.id))
    XCTAssertEqual(stored.kind, .document)
    XCTAssertEqual(stored.tabs.count, 1)
    XCTAssertEqual(stored.tabs[0].body, "Keep this body")
  }
}
