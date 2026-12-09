#if DEBUG
  import XCTest
  @testable import TallylaneDeviceProbe

  private actor FakeScheduler {
    enum Failure: Error { case synthetic }
    var pending = false
    var queryFails = false
    var submissionFails = false
    var queries = 0
    var submissions = 0

    func setPending(_ value: Bool) { pending = value }
    func failQuery() { queryFails = true }
    func failSubmission() { submissionFails = true }
    func counts() -> (Int, Int) { (queries, submissions) }

    func query() throws -> Bool {
      queries += 1
      if queryFails { throw Failure.synthetic }
      return pending
    }

    func submit() throws {
      submissions += 1
      if submissionFails { throw Failure.synthetic }
    }
  }

  private actor PausedStep {
    private var started = false
    private var waitingForStart: CheckedContinuation<Void, Never>?
    private var waitingForRelease: CheckedContinuation<Void, Never>?

    func run() async {
      started = true
      waitingForStart?.resume()
      waitingForStart = nil
      await withCheckedContinuation { waitingForRelease = $0 }
    }

    func waitForStart() async {
      if started { return }
      await withCheckedContinuation { waitingForStart = $0 }
    }

    func release() {
      waitingForRelease?.resume()
      waitingForRelease = nil
    }
  }

  @MainActor
  final class ProbeSchedulingPolicyTests: XCTestCase {
    func testDisabledDoesNotQueryOrSubmit() async {
      let policy = ProbeSchedulingPolicy()
      let scheduler = FakeScheduler()
      let result = await policy.request(
        hasPending: { try await scheduler.query() }, submit: { try await scheduler.submit() })
      XCTAssertEqual(result, .disabled)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 0)
      XCTAssertEqual(counts.1, 0)
    }

    func testExistingRequestIsNotReplaced() async {
      let policy = ProbeSchedulingPolicy()
      let scheduler = FakeScheduler()
      await scheduler.setPending(true)
      await policy.enable()
      let result = await policy.request(
        hasPending: { try await scheduler.query() }, submit: { try await scheduler.submit() })
      XCTAssertEqual(result, .pending)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.1, 0)
    }

    func testAcceptedRequiresReviewBeforeAnotherSubmission() async {
      let policy = ProbeSchedulingPolicy()
      let scheduler = FakeScheduler()
      await policy.enable()
      let first = await policy.request(
        hasPending: { try await scheduler.query() }, submit: { try await scheduler.submit() })
      let blocked = await policy.request(
        hasPending: { try await scheduler.query() }, submit: { try await scheduler.submit() })
      XCTAssertEqual(first, .accepted)
      XCTAssertEqual(blocked, .reviewRequired)
      let acknowledged = await policy.acknowledgeReview()
      XCTAssertTrue(acknowledged)
      await scheduler.setPending(true)
      let checked = await policy.request(
        hasPending: { try await scheduler.query() }, submit: { try await scheduler.submit() })
      XCTAssertEqual(checked, .pending)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.1, 1)
    }

    func testUnknownFailuresRequireReview() async {
      let first = ProbeSchedulingPolicy()
      let badQuery = FakeScheduler()
      await first.enable()
      await badQuery.failQuery()
      let query = await first.request(
        hasPending: { try await badQuery.query() }, submit: { try await badQuery.submit() })
      XCTAssertEqual(query, .queryFailed)
      let queryCounts = await badQuery.counts()
      XCTAssertEqual(queryCounts.1, 0)

      let second = ProbeSchedulingPolicy()
      let badSubmit = FakeScheduler()
      await second.enable()
      await badSubmit.failSubmission()
      let submission = await second.request(
        hasPending: { try await badSubmit.query() }, submit: { try await badSubmit.submit() })
      let retry = await second.request(
        hasPending: { try await badSubmit.query() }, submit: { try await badSubmit.submit() })
      XCTAssertEqual(submission, .submissionUnknown)
      XCTAssertEqual(retry, .reviewRequired)
      let submissionCounts = await badSubmit.counts()
      XCTAssertEqual(submissionCounts.1, 1)
    }

    func testConcurrentRequestsSubmitAtMostOnce() async {
      let policy = ProbeSchedulingPolicy()
      let scheduler = FakeScheduler()
      await policy.enable()
      let results = await withTaskGroup(of: ProbeSchedulingPolicy.Outcome.self) { group in
        for _ in 0..<20 {
          group.addTask {
            await policy.request(
              hasPending: { try await scheduler.query() }, submit: { try await scheduler.submit() })
          }
        }
        var results: [ProbeSchedulingPolicy.Outcome] = []
        for await result in group { results.append(result) }
        return results
      }
      XCTAssertEqual(results.filter { $0 == .accepted }.count, 1)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.0, 1)
      XCTAssertEqual(counts.1, 1)
    }

    func testDisablingDuringPendingCheckPreventsSubmission() async {
      let policy = ProbeSchedulingPolicy()
      let scheduler = FakeScheduler()
      let step = PausedStep()
      await policy.enable()
      let task = Task {
        await policy.request(
          hasPending: {
            await step.run()
            return false
          },
          submit: { try await scheduler.submit() })
      }
      await step.waitForStart()
      await policy.disable()
      await step.release()
      let result = await task.value
      XCTAssertEqual(result, .disabled)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.1, 0)
    }

    func testDisableAndReenableInvalidatesAnEarlierPendingCheck() async {
      let policy = ProbeSchedulingPolicy()
      let scheduler = FakeScheduler()
      let step = PausedStep()
      await policy.enable()
      let task = Task {
        await policy.request(
          hasPending: {
            await step.run()
            return false
          },
          submit: { try await scheduler.submit() })
      }
      await step.waitForStart()
      await policy.disable()
      await policy.enable()
      await step.release()
      let result = await task.value
      XCTAssertEqual(result, .disabled)
      let counts = await scheduler.counts()
      XCTAssertEqual(counts.1, 0)
    }

    func testDisablingDuringSubmissionDoesNotPretendToRetractIt() async {
      let policy = ProbeSchedulingPolicy()
      let step = PausedStep()
      await policy.enable()
      let task = Task {
        await policy.request(hasPending: { false }, submit: { await step.run() })
      }
      await step.waitForStart()
      await policy.disable()
      await step.release()
      let result = await task.value
      XCTAssertEqual(result, .accepted)
    }
  }
#endif
