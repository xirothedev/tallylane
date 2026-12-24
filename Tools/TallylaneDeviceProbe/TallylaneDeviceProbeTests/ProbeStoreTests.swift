#if DEBUG
  import Foundation
  import GRDB
  @testable import TallylaneDeviceProbe
  import XCTest

  @MainActor
  final class ProbeStoreTests: XCTestCase {
    func temporaryDirectory() throws -> URL {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-probe-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      return directory
    }
  }
#endif
