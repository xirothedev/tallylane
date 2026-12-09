#if os(iOS) && DEBUG
  import Foundation
  import XCTest
  @testable import TallylaneDeviceProbe

  @MainActor
  final class ProbeRunLocationTests: XCTestCase {
    private func root() throws -> URL {
      let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-location-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
      return url
    }

    func testExistingRunIsNeverAdoptedOrChanged() throws {
      let root = try root()
      defer { try? FileManager.default.removeItem(at: root) }
      let id = UUID()
      let existing = root.appendingPathComponent("probe-\(id.uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: false)
      let marker = existing.appendingPathComponent("marker")
      let value = Data("synthetic".utf8)
      try value.write(to: marker)
      XCTAssertThrowsError(try ProbeRunLocation.create(in: root, id: id))
      XCTAssertEqual(try Data(contentsOf: marker), value)
      XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: existing.path), ["marker"])
    }

    func testSymlinkRootIsRejectedWithoutCreatingARun() throws {
      let root = try root()
      defer { try? FileManager.default.removeItem(at: root) }
      let target = root.appendingPathComponent("target", isDirectory: true)
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
      let link = root.appendingPathComponent("link")
      try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
      XCTAssertThrowsError(try ProbeRunLocation.create(in: link))
      XCTAssertThrowsError(try ProbeRunLocation.validate(in: link, id: UUID()))
      XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    func testDiscoveryRejectsUnknownFilesWithoutChangingThem() throws {
      let root = try root()
      defer { try? FileManager.default.removeItem(at: root) }
      XCTAssertNil(try ProbeRunLocation.discover(in: root))
      let file = root.appendingPathComponent("unknown")
      let value = Data("synthetic".utf8)
      try value.write(to: file)
      XCTAssertThrowsError(try ProbeRunLocation.discover(in: root))
      XCTAssertEqual(try Data(contentsOf: file), value)
    }

    func testNewRunRequiresProtectionMetadata() throws {
      let root = try root()
      defer { try? FileManager.default.removeItem(at: root) }
      let id = UUID()
      let directory = root.appendingPathComponent("probe-\(id.uuidString)", isDirectory: true)
      do {
        let file = try ProbeRunLocation.create(in: root, id: id)
        XCTAssertEqual(file.lastPathComponent, "synthetic.sqlite")
        XCTAssertEqual(try ProbeRunLocation.validate(in: root, id: id), file)
        XCTAssertEqual(try ProbeRunLocation.discover(in: root), id)
        XCTAssertEqual(try Data(contentsOf: file).count, 0)
        for url in [directory, file] {
          let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
          XCTAssertEqual(
            attributes[.protectionKey] as? String,
            FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
        }
        XCTAssertEqual(
          try directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
            .isExcludedFromBackup, true)
      } catch {
        #if targetEnvironment(simulator)
          if let attributes = try? FileManager.default.attributesOfItem(atPath: directory.path),
            attributes[.protectionKey] == nil
          {
            throw XCTSkip("Simulator does not report the required protection metadata")
          }
        #endif
        XCTFail("New synthetic location could not be created with verified protection")
      }
    }
  }
#endif
