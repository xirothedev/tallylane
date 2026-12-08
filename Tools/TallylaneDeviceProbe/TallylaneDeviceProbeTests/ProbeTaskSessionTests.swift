#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylaneDeviceProbe

  private nonisolated final class SessionReports: @unchecked Sendable {
    private let lock = NSLock()
    private var outcomes: [ProbeCompletionGate.Outcome] = []
    func append(_ value: ProbeCompletionGate.Outcome) {
      lock.lock()
      defer { lock.unlock() }
      outcomes.append(value)
    }
    func values() -> [ProbeCompletionGate.Outcome] {
      lock.lock()
      defer { lock.unlock() }
      return outcomes
    }
  }

  private actor SessionPausedWork {
    private var started = false
    private var completed = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    func run() async {
      started = true
      startWaiter?.resume()
      startWaiter = nil
      await withCheckedContinuation { releaseWaiter = $0 }
      completed = true
    }
    func waitForStart() async {
      if started { return }
      await withCheckedContinuation { startWaiter = $0 }
    }
    func release() {
      releaseWaiter?.resume()
      releaseWaiter = nil
    }
    func didComplete() -> Bool { completed }
  }

  @MainActor
  final class ProbeTaskSessionTests: XCTestCase {
    func testExpirationBeforeStartReportsOnceAndDoesNotStart() async {
      let reports = SessionReports()
      let session = ProbeTaskSession(report: { reports.append($0) })
      session.expire()
      session.expire()
      let started = session.start(
        staged: { UUID() }, recordInvocation: { _ in }, complete: { _ in })
      await session.waitForWorker()
      XCTAssertFalse(started)
      XCTAssertEqual(reports.values(), [.expired])
    }

    func testSuccessAndFailureEachReportOnce() async {
      for hasIntent in [false, true] {
        let reports = SessionReports()
        let session = ProbeTaskSession(report: { reports.append($0) })
        let id = UUID()
        XCTAssertTrue(
          session.start(
            staged: { hasIntent ? id : nil }, recordInvocation: { _ in }, complete: { _ in }))
        await session.waitForWorker()
        session.expire()
        XCTAssertEqual(reports.values(), [hasIntent ? .succeeded : .failed])
      }
    }

    func testExpirationDoesNotWaitForCommitOrReportTwice() async {
      let reports = SessionReports()
      let session = ProbeTaskSession(report: { reports.append($0) })
      let work = SessionPausedWork()
      XCTAssertTrue(
        session.start(
          staged: { UUID() }, recordInvocation: { _ in }, complete: { _ in await work.run() }))
      await work.waitForStart()
      session.expire()
      XCTAssertEqual(reports.values(), [.expired])
      await work.release()
      await session.waitForWorker()
      let completed = await work.didComplete()
      XCTAssertTrue(completed)
      XCTAssertEqual(reports.values(), [.expired])
    }

    func testConcurrentStartsAcceptOnlyOneWorker() async {
      let reports = SessionReports()
      let session = ProbeTaskSession(report: { reports.append($0) })
      let starts = await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<20 {
          group.addTask {
            session.start(staged: { nil }, recordInvocation: { _ in }, complete: { _ in })
          }
        }
        var results: [Bool] = []
        for await result in group { results.append(result) }
        return results
      }
      await session.waitForWorker()
      XCTAssertEqual(starts.filter { $0 }.count, 1)
      XCTAssertEqual(reports.values(), [.failed])
    }
  }
#endif
