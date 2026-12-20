#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class PendingCaptureStoreTests: XCTestCase {
    private func base() throws -> URL {
      let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-pending-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
      return url
    }

    private func capture(_ index: Int) -> PendingCapture {
      PendingCapture(
        id: UUID(), receivedAt: Date(timeIntervalSince1970: TimeInterval(index)),
        channel: "notification", bank: "mb", bundleIdentifier: "MB Bank", appName: "",
        title: "Title \(index)", subtitle: nil, body: "Body \(index)", sender: nil,
        recipients: nil)
    }

    func testAppendAndReadPreserveOrderAndFields() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let store = PendingCaptureStore()
      let first = capture(1)
      let second = capture(2)
      try await store.append(first, in: base)
      try await store.append(second, in: base)
      let records = try await store.readAll(in: base)
      XCTAssertEqual(records, [first, second])
    }

    func testReadWithoutStoreIsEmpty() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let records = try await PendingCaptureStore().readAll(in: base)
      XCTAssertTrue(records.isEmpty)
    }

    func testDeleteAllRemovesEverything() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let store = PendingCaptureStore()
      try await store.append(capture(1), in: base)
      try await store.append(capture(2), in: base)
      try await store.deleteAll(in: base)
      let records = try await store.readAll(in: base)
      XCTAssertTrue(records.isEmpty)
    }

    func testDeletingOneCapturePreservesTheOthersAcrossReopen() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let store = PendingCaptureStore()
      let first = capture(1)
      let second = capture(2)
      try await store.append(first, in: base)
      try await store.append(second, in: base)
      let remaining = try await store.remove(id: first.id, in: base)
      XCTAssertEqual(remaining, [second])
      let reopened = PendingCaptureStore()
      let retried = try await reopened.remove(id: first.id, in: base)
      XCTAssertEqual(retried, [second])
    }

    func testCoordinatedAppendAndDeletionPreserveUnrelatedCaptures() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let original = capture(0)
      let initialStore = PendingCaptureStore()
      try await initialStore.append(original, in: base)
      let added = (1...12).map(capture)
      try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask {
          _ = try await PendingCaptureStore().remove(id: original.id, in: base)
        }
        for capture in added {
          group.addTask {
            try await PendingCaptureStore().append(capture, in: base)
          }
        }
        try await group.waitForAll()
      }
      let records = try await initialStore.readAll(in: base)
      XCTAssertEqual(Set(records.map(\.id)), Set(added.map(\.id)))
      XCTAssertEqual(records.count, added.count)
    }

    func testMalformedLineFailsTheReadInsteadOfBeingSkipped() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let store = PendingCaptureStore()
      try await store.append(capture(1), in: base)
      let file = base.appendingPathComponent("PendingCaptures/captures.jsonl")
      let handle = try XCTUnwrap(FileHandle(forWritingTo: file))
      try handle.seekToEnd()
      try handle.write(contentsOf: Data("not json\n".utf8))
      try handle.close()
      let damaged = try Data(contentsOf: file)
      do {
        _ = try await store.readAll(in: base)
        XCTFail("A malformed capture line must not be skipped silently")
      } catch let error as PendingCaptureStore.StoreError {
        XCTAssertEqual(error, .damaged)
      }
      do {
        try await store.append(capture(2), in: base)
        XCTFail("Appending must not rewrite unreadable data")
      } catch let error as PendingCaptureStore.StoreError {
        XCTAssertEqual(error, .damaged)
      }
      XCTAssertEqual(try Data(contentsOf: file), damaged)
      try await store.deleteAll(in: base)
      let cleared = try await store.readAll(in: base)
      XCTAssertTrue(cleared.isEmpty)
    }
  }
#endif
