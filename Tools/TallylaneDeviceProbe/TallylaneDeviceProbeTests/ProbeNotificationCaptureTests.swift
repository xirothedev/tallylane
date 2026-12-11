#if os(iOS) && DEBUG
  import Foundation
  import XCTest
  @testable import TallylaneDeviceProbe

  final class ProbeNotificationCaptureTests: XCTestCase {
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
        bank: "mb",
        bundleIdentifier: "com.example.bank",
        appName: "Example Bank",
        title: "Example Bank",
        subtitle: nil,
        body: "TK <ACCOUNT> -\(index).000 VND",
        sender: nil,
        recipients: nil,
        skipped: nil)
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

    func testSensitiveTextIsDetectedInVietnameseAndEnglish() {
      XCTAssertTrue(SensitiveText.containsCode("Mã OTP của bạn là 123456"))
      XCTAssertTrue(SensitiveText.containsCode("ma xac thuc: 123456"))
      XCTAssertTrue(SensitiveText.containsCode("Your verification code is 123456"))
      XCTAssertTrue(SensitiveText.containsCode("Mật khẩu đăng nhập mới của bạn"))
      XCTAssertFalse(SensitiveText.containsCode("TK 123|GD: -20,000VND 09/12/26 09:35 |SD: 35,517VND"))
      XCTAssertFalse(SensitiveText.containsCode("Mã tham chiếu 123456"))
    }

    func testLegacyRecordWithoutBankStillDecodes() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let log = ProbeNotificationLog()
      try await log.append(capture(1), in: base)
      let file = base.appendingPathComponent("TallylaneNotificationCapture/captures.jsonl")
      let legacy = """
        {"id":"\(UUID().uuidString)","recordedAt":"2026-12-08T17:28:10Z","receivedAt":"2026-12-08T17:28:09Z","channel":"notification:mb","bundleIdentifier":"MB Bank","appName":"","title":"t","subtitle":"","body":"b","sender":"","recipients":""}
        """
      let handle = try XCTUnwrap(FileHandle(forWritingTo: file))
      try handle.seekToEnd()
      try handle.write(contentsOf: Data((legacy + "\n").utf8))
      try handle.close()
      let records = try await log.readAll(in: base)
      XCTAssertEqual(records.count, 2)
      XCTAssertNil(records[1].bank)
      XCTAssertEqual(records[1].channel, "notification:mb")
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
  }
#endif
