#if DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  private actor FakeOneShotScheduler {
    enum FakeError: Error { case failed }
    let pending: Bool
    let queryFails: Bool
    let submitFails: Bool
    private var queries = 0
    private var submissions = 0

    init(pending: Bool = false, queryFails: Bool = false, submitFails: Bool = false) {
      self.pending = pending
      self.queryFails = queryFails
      self.submitFails = submitFails
    }

    func query() throws -> Bool {
      queries += 1
      if queryFails { throw FakeError.failed }
      return pending
    }

    func submit() throws {
      submissions += 1
      if submitFails { throw FakeError.failed }
    }

    func counts() -> (Int, Int) { (queries, submissions) }
  }

  @MainActor
  final class ProbeOneShotCoordinatorTests: XCTestCase {
    func testPendingConsumesClaimWithoutStagingOrSubmission() async throws {
      let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(), create: true)
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeOneShotCoordinator(testing: ledger, store: store)
      let scheduler = FakeOneShotScheduler(pending: true)
      let first = await coordinator.request(
        id: UUID(), hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      let second = await coordinator.request(
        id: UUID(), hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      XCTAssertEqual(first, .pending)
      XCTAssertEqual(second, .alreadyClaimed)
      XCTAssertNil(try store.staged())
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 1)
      XCTAssertEqual(counts.1, 0)
    }

    func testUncertainSubmissionKeepsIntentAndDoesNotRetry() async throws {
      let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(), create: true)
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeOneShotCoordinator(testing: ledger, store: store)
      let scheduler = FakeOneShotScheduler(submitFails: true)
      let id = UUID()
      let result = await coordinator.request(
        id: id, hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      XCTAssertEqual(result, .unknown)
      XCTAssertEqual(try ledger.claimedID(), id)
      XCTAssertEqual(try store.staged(), id)
      let replacement = ProbeOneShotCoordinator(testing: ledger, store: store)
      let retry = await replacement.request(
        id: UUID(), hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      XCTAssertEqual(retry, .alreadyClaimed)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 1)
      XCTAssertEqual(counts.1, 1)
    }

    func testFailedQueryDoesNotStageOrSubmitAndCannotRetry() async throws {
      let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(), create: true)
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeOneShotCoordinator(testing: ledger, store: store)
      let scheduler = FakeOneShotScheduler(queryFails: true)
      let result = await coordinator.request(
        id: UUID(), hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      XCTAssertEqual(result, .unknown)
      XCTAssertNil(try store.staged())
      let retry = await coordinator.request(
        id: UUID(), hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      XCTAssertEqual(retry, .alreadyClaimed)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 1)
      XCTAssertEqual(counts.1, 0)
    }

    func testAcceptedFakeRequestLeavesIntentForInvocation() async throws {
      let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(), create: true)
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let coordinator = ProbeOneShotCoordinator(testing: ledger, store: store)
      let scheduler = FakeOneShotScheduler()
      let id = UUID()
      let result = await coordinator.request(
        id: id, hasPending: { try await scheduler.query() },
        submit: { try await scheduler.submit() })
      XCTAssertEqual(result, .accepted)
      XCTAssertEqual(try store.staged(), id)
      XCTAssertTrue(try store.invocations().isEmpty)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.1, 1)
    }

    func testSeparateCoordinatorsSubmitAtMostOnce() async throws {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(
          "tallylane-submit-composition-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("claims.sqlite").path
      var config = Configuration()
      config.busyMode = .timeout(2)
      let firstLedger = try ProbeSubmissionLedger(
        queue: DatabaseQueue(path: path, configuration: config), create: true)
      let secondLedger = try ProbeSubmissionLedger(
        queue: DatabaseQueue(path: path, configuration: config), create: false)
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let first = ProbeOneShotCoordinator(testing: firstLedger, store: store)
      let second = ProbeOneShotCoordinator(testing: secondLedger, store: store)
      let scheduler = FakeOneShotScheduler()
      let outcomes = await withTaskGroup(of: ProbeOneShotCoordinator.Outcome.self) { group in
        for coordinator in [first, second] {
          group.addTask {
            await coordinator.request(
              id: UUID(), hasPending: { try await scheduler.query() },
              submit: { try await scheduler.submit() })
          }
        }
        var results: [ProbeOneShotCoordinator.Outcome] = []
        for await result in group { results.append(result) }
        return results
      }
      XCTAssertEqual(outcomes.filter { $0 == .accepted }.count, 1)
      XCTAssertEqual(outcomes.filter { $0 == .alreadyClaimed }.count, 1)
      XCTAssertEqual(try firstLedger.claimedID(), try store.staged())
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 1)
      XCTAssertEqual(counts.1, 1)
    }
  }
#endif
