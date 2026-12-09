#if os(iOS) && DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  private nonisolated final class ClaimValidation: @unchecked Sendable {
    enum Failure: Error { case synthetic }
    private let lock = NSLock()
    private var calls = 0

    func failAfterClaim() throws {
      lock.lock()
      defer { lock.unlock() }
      calls += 1
      if calls == 2 { throw Failure.synthetic }
    }
  }

  private actor ClaimSchedulerCounter {
    private var queries = 0
    private var submissions = 0
    func query() -> Bool {
      queries += 1
      return false
    }
    func submit() { submissions += 1 }
    func counts() -> (Int, Int) { (queries, submissions) }
  }

  @MainActor
  final class ProbeClaimRegistryTests: XCTestCase {
    func testPostClaimValidationFailureStopsFakeSchedulingAndKeepsClaim() async throws {
      let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(), create: true)
      let validator = ClaimValidation()
      let claim = ProbeProtectedClaim(testing: ledger, validate: { try validator.failAfterClaim() })
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let protected = ProbeProtectedStore(testing: store, validate: {})
      let coordinator = ProbeOneShotCoordinator(testing: claim, store: protected)
      let scheduler = ClaimSchedulerCounter()
      let id = UUID()
      let outcome = await coordinator.request(
        id: id, hasPending: { await scheduler.query() }, submit: { await scheduler.submit() })
      XCTAssertEqual(outcome, .unknown)
      XCTAssertEqual(try ledger.claimedID(), id)
      XCTAssertNil(try store.staged())
      let retry = await coordinator.request(
        id: UUID(), hasPending: { await scheduler.query() }, submit: { await scheduler.submit() })
      XCTAssertEqual(retry, .alreadyClaimed)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 0)
      XCTAssertEqual(counts.1, 0)
    }

    func testExistingUnknownRootIsNeverReplaced() throws {
      let base = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-claim-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: base) }
      let root = base.appendingPathComponent("TallylaneDeviceProbeClaim-v1", isDirectory: true)
      try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
      let sentinel = root.appendingPathComponent("sentinel")
      let contents = Data("synthetic-sentinel".utf8)
      try contents.write(to: sentinel)
      XCTAssertThrowsError(try ProbeClaimRegistry.create(in: base))
      XCTAssertThrowsError(try ProbeClaimRegistry.open(in: base))
      XCTAssertEqual(try Data(contentsOf: sentinel), contents)
      XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["sentinel"])
    }

    func testNewSyntheticClaimRegistrySurvivesReopen() throws {
      let base = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-claim-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: base, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: base) }
      let root = base.appendingPathComponent("TallylaneDeviceProbeClaim-v1", isDirectory: true)
      let claim: ProbeProtectedClaim
      do {
        claim = try ProbeClaimRegistry.create(in: base)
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
      let id = UUID()
      XCTAssertTrue(try claim.claim(id))
      let reopened = try ProbeClaimRegistry.open(in: base)
      XCTAssertEqual(try reopened.claimedID(), id)
      XCTAssertFalse(try reopened.claim(UUID()))
      XCTAssertThrowsError(try ProbeClaimRegistry.create(in: base))
    }
  }
#endif
