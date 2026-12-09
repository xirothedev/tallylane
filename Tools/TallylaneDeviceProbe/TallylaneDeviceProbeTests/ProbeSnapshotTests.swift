#if os(iOS) && DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  @MainActor
  final class ProbeSnapshotTests: XCTestCase {
    func testSnapshotDistinguishesInvocationFromSavedResult() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let protected = ProbeProtectedStore(testing: store, validate: {})
      let occurrence = UUID()
      let attempt = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      XCTAssertTrue(
        try store.recordInvocation(.init(attempt: attempt, occurrence: occurrence, timestamp: 100)))
      let active = try ProbeSnapshot.read(from: protected)
      XCTAssertTrue(active.hasStagedIntent)
      XCTAssertEqual(active.observations.count, 1)
      XCTAssertEqual(active.observations.first?.invokedAt, 100)
      XCTAssertNil(active.observations.first?.completedAt)
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 101), .inserted)
      let completed = try ProbeSnapshot.read(from: protected)
      XCTAssertFalse(completed.hasStagedIntent)
      XCTAssertEqual(completed.observations.first?.completedAt, 101)
    }

    func testSnapshotShowsAtMostTwentyRecentObservations() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let protected = ProbeProtectedStore(testing: store, validate: {})
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      for timestamp in 0..<25 {
        XCTAssertTrue(
          try store.recordInvocation(
            .init(
              attempt: UUID(), occurrence: occurrence, timestamp: Int64(timestamp))))
      }
      let snapshot = try ProbeSnapshot.read(from: protected)
      XCTAssertEqual(snapshot.observations.count, 20)
      XCTAssertEqual(snapshot.observations.first?.invokedAt, 24)
      XCTAssertEqual(snapshot.observations.last?.invokedAt, 5)
    }
  }
#endif
