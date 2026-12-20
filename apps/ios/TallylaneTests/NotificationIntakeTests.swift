#if canImport(Tallylane)
  import Foundation
  @testable import Tallylane
  import XCTest

  @MainActor
  final class NotificationIntakeTests: XCTestCase {
    private func base() throws -> URL {
      let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-intake-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
      return url
    }

    func testSensitiveNotificationIsNeverStored() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let forwarded = NotificationIntake.Forwarded(
        title: "MB Bank", subtitle: nil, body: "Mã OTP của bạn là 123456",
        receivedAt: Date(timeIntervalSince1970: 1), bundleIdentifier: nil, appName: nil,
        sender: nil, recipients: nil, channel: "notification", bank: "mb")
      let outcome = try await NotificationIntake.handle(forwarded, in: base)
      XCTAssertEqual(outcome, .sensitive)
      let records = try await PendingCaptureStore.shared.readAll(in: base)
      XCTAssertTrue(records.isEmpty)
    }

    func testCaptureIsStoredWithCleanedText() async throws {
      let base = try base()
      defer { try? FileManager.default.removeItem(at: base) }
      let forwarded = NotificationIntake.Forwarded(
        title: "MB\u{0}Bank", subtitle: nil, body: "TK 1|GD: -20,000VND",
        receivedAt: Date(timeIntervalSince1970: 60), bundleIdentifier: "MB Bank",
        appName: "", sender: nil, recipients: nil, channel: "notification", bank: "mb")
      let outcome = try await NotificationIntake.handle(forwarded, in: base)
      guard case .stored(let capture) = outcome else { return XCTFail("Expected a stored capture") }
      XCTAssertEqual(capture.title, "MBBank")
      let records = try await PendingCaptureStore.shared.readAll(in: base)
      XCTAssertEqual(records, [capture])
    }

    func testMBDisplayNameRoutesToStructuredReading() throws {
      let forwarded = NotificationIntake.Forwarded(
        title: "Alert", subtitle: nil,
        body: "TK 00xx000 | GD: -42,000VND 12/12/26 09:30 | SD: 0VND | ND: Test",
        receivedAt: Date(timeIntervalSince1970: 60), bundleIdentifier: nil, appName: "MB Bank",
        sender: nil, recipients: nil, channel: "notification", bank: "other")
      guard case .stored(let capture) = NotificationIntake.capture(forwarded) else {
        return XCTFail("Expected a stored capture")
      }
      let reading = try NotificationIntake.read(capture)
      XCTAssertEqual(capture.bank, "mb")
      XCTAssertNil(capture.bundleIdentifier)
      XCTAssertEqual(reading.reading.accountHint, "00xx000")
      XCTAssertEqual(reading.reading.movement.balance?.minorUnits, 0)
      XCTAssertEqual(reading.reading.occurredAt?.minute, 30)
      XCTAssertEqual(reading.detail, "Test")
    }
  }
#endif
