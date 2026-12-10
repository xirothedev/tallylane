import Foundation
import XCTest

final class FixtureCatalogTests: XCTestCase {
  private func fixtureURLs() throws -> [URL] {
    // The test source is five directories below the repository root.
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // PortableChecksTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // PortableChecks
      .deletingLastPathComponent()  // Tools
      .deletingLastPathComponent()  // repository root
    let directory = root.appendingPathComponent("apps/ios/Fixtures/Notifications")
    return try FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil
    )
    .filter { $0.pathExtension == "json" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  func testEveryFixtureHasTheCurrentShape() throws {
    let urls = try fixtureURLs()
    XCTAssertFalse(urls.isEmpty)
    for url in urls {
      let name = url.lastPathComponent
      let data = try Data(contentsOf: url)
      let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any], name)
      XCTAssertEqual(object["schemaVersion"] as? Int, 2, name)
      XCTAssertNotNil(object["sourceApp"] as? String, name)
      XCTAssertNil(object["sourceBundleID"], name)
      XCTAssertNil(object["sourceAppName"], name)
      let payload = try XCTUnwrap(object["payload"] as? [String: Any], name)
      for field in ["title", "body"] {
        XCTAssertNotNil(payload[field] as? String, "\(name): \(field)")
      }
      if let expected = object["expected"] as? [String: Any] {
        XCTAssertNotNil(expected["currency"] as? String, name)
        XCTAssertNotNil(expected["amount"] as? Int, name)
        XCTAssertNotNil(expected["direction"] as? String, name)
        XCTAssertNil(expected["eventKind"], name)
      }
    }
  }
}
