#if canImport(Tallylane)
  import Foundation
  import XCTest
  @testable import Tallylane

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
      do {
        _ = try await store.readAll(in: base)
        XCTFail("A malformed capture line must not be skipped silently")
      } catch {}
    }
  }
#endif
