#if os(iOS) && DEBUG
  import Foundation
  import XCTest
  @testable import TallylaneDeviceProbe

  @MainActor
  final class ProbeRegistryTests: XCTestCase {
    private func base() throws -> URL {
      let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-registry-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
      return url
    }

    func testExistingUnknownRootIsNotChangedOrAdopted() throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let root = base.appendingPathComponent("TallylaneDeviceProbeRuns", isDirectory: true)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
      let marker = root.appendingPathComponent("unknown")
      let value = Data("synthetic".utf8)
      try value.write(to: marker)
      XCTAssertThrowsError(try ProbeRegistry.create(in: base))
      XCTAssertThrowsError(try ProbeRegistry.open(in: base))
      XCTAssertEqual(try Data(contentsOf: marker), value)
      XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["unknown"])
    }

    func testMissingAndSymlinkBasesAreRejectedWithoutCreatingRuns() throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let missing = base.appendingPathComponent("missing", isDirectory: true)
      XCTAssertThrowsError(try ProbeRegistry.create(in: missing))
      XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
      let target = base.appendingPathComponent("target", isDirectory: true)
      try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
      let link = base.appendingPathComponent("link")
      try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
      XCTAssertThrowsError(try ProbeRegistry.create(in: link))
      XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    func testSyntheticRegistryReopensAndPreservesObservation() throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let root = base.appendingPathComponent("TallylaneDeviceProbeRuns", isDirectory: true)
      let store: ProbeProtectedStore
      do {
        store = try ProbeRegistry.create(in: base)
      } catch {
        #if targetEnvironment(simulator)
          if let attributes = try? FileManager.default.attributesOfItem(atPath: root.path),
            attributes[.protectionKey] == nil
          {
            throw XCTSkip("Simulator does not report the required protection metadata")
          }
        #endif
        throw error
      }
      let occurrence = UUID()
      let invocation = ProbeStore.Invocation(
        attempt: UUID(), occurrence: occurrence, timestamp: 100)
      XCTAssertTrue(try store.stage(occurrence))
      XCTAssertTrue(try store.recordInvocation(invocation))
      XCTAssertEqual(try store.complete(occurrence, marker: 101), .inserted)
      let reopened = try ProbeRegistry.open(in: base)
      XCTAssertEqual(try reopened.invocations(), [invocation])
      XCTAssertEqual(try reopened.complete(occurrence, marker: 102), .existing(101))
      XCTAssertThrowsError(try ProbeRegistry.create(in: base))
    }
  }
#endif
