#if canImport(Tallylane)
  import XCTest

  @testable import Tallylane

  @MainActor final class SensitiveTextTests: XCTestCase {
    func testOneTimeCodesAreRefused() {
      for text in [
        "Mã OTP của bạn là 123456", "ma xac thuc: 123456", "Mã xac thuc: 123456",
        "Your verification code is 123456",
      ] {
        XCTAssertTrue(SensitiveText.containsSensitiveCode(text), text)
      }
    }

    func testOrdinaryWordsAreNotMistakenForCodes() {
      XCTAssertFalse(SensitiveText.containsSensitiveCode("Hotpot 20,000VND"))
      XCTAssertFalse(SensitiveText.containsSensitiveCode("TK 1|GD: -20,000VND"))
    }

    func testRetiredCapturesAreRemovedFromTheDevice() throws {
      let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
      let directory = base.appending(path: "PendingCaptures", directoryHint: .isDirectory)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try Data("raw".utf8).write(to: directory.appending(path: "captures.jsonl"))
      defer { try? FileManager.default.removeItem(at: base) }

      RetiredNotificationCaptures.remove(from: base)

      XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }
  }
#endif
