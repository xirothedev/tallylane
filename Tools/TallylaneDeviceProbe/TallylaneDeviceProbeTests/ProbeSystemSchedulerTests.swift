#if os(iOS) && DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  @MainActor
  final class ProbeSystemSchedulerTests: XCTestCase {
    func testIdentifierMatchesPermittedBundleConfiguration() {
      let identifiers =
        Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
      XCTAssertEqual(identifiers, [ProbeSystemScheduler.identifier])
      let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
      XCTAssertEqual(modes, ["fetch"])
    }

    func testFailedRegistrationDoesNotStageOrSubmit() async throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeCoordinator(testing: store)
      await coordinator.enable()
      let result = await ProbeSystemScheduler.request(
        through: coordinator, occurrence: UUID(), registrationSucceeded: false)
      XCTAssertEqual(result, .registrationFailed)
      XCTAssertNil(try store.staged())
    }
  }
#endif
