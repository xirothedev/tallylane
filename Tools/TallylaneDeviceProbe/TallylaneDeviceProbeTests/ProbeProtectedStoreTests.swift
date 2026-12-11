#if os(iOS) && DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  private nonisolated final class FakeValidation: @unchecked Sendable {
    enum Failure: Error { case synthetic }
    private let lock = NSLock()
    private var calls = 0
    private let failAt: Int

    init(failAt: Int) { self.failAt = failAt }

    func check() throws {
      lock.lock()
      defer { lock.unlock() }
      calls += 1
      if calls == failAt { throw Failure.synthetic }
    }
  }

  @MainActor
  final class ProbeProtectedStoreTests: XCTestCase {
    func testValidationFailureBeforeStageMakesNoWrite() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let validator = FakeValidation(failAt: 1)
      let protected = ProbeProtectedStore(testing: store, validate: { try validator.check() })
      XCTAssertThrowsError(try protected.stage(UUID()))
      XCTAssertNil(try store.staged())
    }

    func testValidationFailureAfterStageLeavesUncertainIntent() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let validator = FakeValidation(failAt: 2)
      let protected = ProbeProtectedStore(testing: store, validate: { try validator.check() })
      let occurrence = UUID()
      XCTAssertThrowsError(try protected.stage(occurrence))
      XCTAssertEqual(try store.staged(), occurrence)
    }

    func testValidationFailureAfterCompletionCanLeaveCommittedResult() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let validator = FakeValidation(failAt: 2)
      let protected = ProbeProtectedStore(testing: store, validate: { try validator.check() })
      XCTAssertThrowsError(try protected.complete(occurrence, marker: 1))
      XCTAssertNil(try store.staged())
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 2), .existing(1))
    }

    func testSnapshotIsUnavailableIfPostReadValidationFails() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      let validator = FakeValidation(failAt: 2)
      let protected = ProbeProtectedStore(testing: store, validate: { try validator.check() })
      XCTAssertThrowsError(try protected.snapshot())
      XCTAssertEqual(try store.staged(), occurrence)
    }

    func testMissingRootIsRejectedWithoutCreatingIt() throws {
      let missing = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-missing-\(UUID().uuidString)", isDirectory: true)
      XCTAssertThrowsError(try ProbeProtectedStore.open(in: missing, id: UUID()))
      XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }

    func testProtectedStoreStagesCompletesAndReopensSyntheticRun() throws {
      let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-store-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: root) }
      let runID = UUID()
      let directory = root.appendingPathComponent("probe-\(runID.uuidString)", isDirectory: true)
      let store: ProbeProtectedStore
      do {
        store = try ProbeProtectedStore.create(in: root, id: runID)
      } catch {
        #if targetEnvironment(simulator)
          if let attributes = try? FileManager.default.attributesOfItem(atPath: directory.path),
            attributes[.protectionKey] == nil
          {
            throw XCTSkip("Simulator does not report the required protection metadata")
          }
        #endif
        throw error
      }
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      XCTAssertEqual(try store.staged(), occurrence)
      XCTAssertEqual(try store.complete(occurrence, marker: 101), .inserted)
      let reopened = try ProbeProtectedStore.open(in: root, id: runID)
      XCTAssertNil(try reopened.staged())
      XCTAssertEqual(try reopened.complete(occurrence, marker: 202), .existing(101))
    }

    func testNewSyntheticWALFilesHaveProtectionMetadata() throws {
      let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-wal-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: root) }
      let runID = UUID()
      let directory = root.appendingPathComponent("probe-\(runID.uuidString)", isDirectory: true)
      let file: URL
      do {
        file = try ProbeRunLocation.create(in: root, id: runID)
      } catch {
        #if targetEnvironment(simulator)
          if let attributes = try? FileManager.default.attributesOfItem(atPath: directory.path),
            attributes[.protectionKey] == nil
          {
            throw XCTSkip("Simulator does not report the required protection metadata")
          }
        #endif
        throw error
      }

      let occurrence = UUID()
      do {
        var config = Configuration()
        config.journalMode = .wal
        let queue = try DatabaseQueue(path: file.path, configuration: config)
        let store = try ProbeStore(queue: queue, create: true)
        XCTAssertTrue(try store.stage(occurrence))
        XCTAssertEqual(try store.completeStaged(occurrence, marker: 101), .inserted)
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: directory.path))
        for name in ["synthetic.sqlite", "synthetic.sqlite-wal", "synthetic.sqlite-shm"] {
          XCTAssertTrue(names.contains(name), "Expected synthetic WAL sidecar")
          let attributes = try FileManager.default.attributesOfItem(
            atPath: directory.appendingPathComponent(name).path)
          XCTAssertEqual(
            attributes[.protectionKey] as? String,
            FileProtectionType.completeUntilFirstUserAuthentication.rawValue)
        }
        XCTAssertEqual(try ProbeRunLocation.validate(in: root, id: runID), file)
      }
      var config = Configuration()
      config.journalMode = .wal
      let reopened = try ProbeStore(
        queue: DatabaseQueue(path: file.path, configuration: config), create: false)
      XCTAssertEqual(try reopened.completeStaged(occurrence, marker: 202), .existing(101))
      XCTAssertEqual(try ProbeRunLocation.validate(in: root, id: runID), file)
    }
  }
#endif
