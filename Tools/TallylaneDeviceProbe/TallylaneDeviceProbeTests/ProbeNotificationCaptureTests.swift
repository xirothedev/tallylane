#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylaneDeviceProbe

  #if os(iOS)
    import AppIntents
  #endif

  final class ProbeNotificationCaptureTests: XCTestCase {
    private struct ReadFailure: Error {}

    private func base() throws -> URL {
      let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-capture-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
      return url
    }

    private func capture(_ index: Int) -> ProbeNotificationCapture {
      ProbeNotificationCapture(
        id: UUID(),
        recordedAt: Date(timeIntervalSince1970: TimeInterval(index)),
        receivedAt: Date(timeIntervalSince1970: TimeInterval(index)),
        channel: "notification",
        bundleIdentifier: "com.example.bank",
        appName: "Example Bank",
        title: "Example Bank",
        subtitle: nil,
        body: "TK <ACCOUNT> -\(index).000 VND",
        sender: nil,
        recipients: nil)
    }

    func testAppendAndReadPreserveEveryFieldInOrder() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let log = ProbeNotificationLog()
      let first = capture(1)
      let second = capture(2)
      try await log.append(first, in: base)
      try await log.append(second, in: base)
      let records = try await log.readAll(in: base)
      XCTAssertEqual(records, [first, second])
    }

    func testReadWithoutLogReturnsEmpty() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let records = try await ProbeNotificationLog().readAll(in: base)
      XCTAssertTrue(records.isEmpty)
    }

    func testDeleteAllRemovesEveryCapture() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let log = ProbeNotificationLog()
      try await log.append(capture(1), in: base)
      try await log.append(capture(2), in: base)
      try await log.deleteAll(in: base)
      let records = try await log.readAll(in: base)
      XCTAssertTrue(records.isEmpty)
    }

    func testMalformedLineIsRejectedRatherThanSkipped() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let log = ProbeNotificationLog()
      try await log.append(capture(1), in: base)
      let file = base.appendingPathComponent("TallylaneNotificationCapture/captures.jsonl")
      let handle = try XCTUnwrap(FileHandle(forWritingTo: file))
      try handle.seekToEnd()
      try handle.write(contentsOf: Data("not json\n".utf8))
      try handle.close()
      do {
        _ = try await log.readAll(in: base)
        XCTFail("A malformed capture line must not be skipped silently")
      } catch {}
    }

    func testAppendFailsClosedWithoutChangingLogWhenExistingDataCannotBeRead() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let writer = ProbeNotificationLog()
      let first = capture(1)
      try await writer.append(first, in: base)
      let file = base.appendingPathComponent("TallylaneNotificationCapture/captures.jsonl")
      let before = try Data(contentsOf: file)
      let failing = ProbeNotificationLog(readFile: { _ in throw ReadFailure() })
      do {
        try await failing.append(capture(2), in: base)
        XCTFail("An unreadable log must not be treated as empty")
      } catch {}
      XCTAssertEqual(try Data(contentsOf: file), before)
      let records = try await writer.readAll(in: base)
      XCTAssertEqual(records, [first])
    }

    #if os(iOS)
      func testRecordIntentTakesNoPayloadAndFailsClosed() async {
        let intent = RecordNotificationIntent()
        do {
          _ = try await intent.perform()
          XCTFail("The notification capture entry point must fail closed")
        } catch {}
      }
    #endif
  }
#endif
