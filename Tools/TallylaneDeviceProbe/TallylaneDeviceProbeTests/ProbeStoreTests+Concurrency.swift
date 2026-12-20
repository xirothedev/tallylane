#if DEBUG
  import Foundation
  import GRDB
  @testable import TallylaneDeviceProbe
  import XCTest

  @MainActor
  extension ProbeStoreTests {
    func testExistingSchemaCanBeCheckedThroughReadOnlyConnection() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      do {
        _ = try ProbeStore(queue: DatabaseQueue(path: path), create: true)
      }
      var config = Configuration()
      config.readonly = true
      let queue = try DatabaseQueue(path: path, configuration: config)
      let store = try ProbeStore(queue: queue, create: false)
      XCTAssertNil(try store.staged())
      XCTAssertThrowsError(try store.stage(UUID()))
    }

    func testReadOnlyPreflightRejectsUnknownDatabaseWithoutChangingItsBytes() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let file = directory.appendingPathComponent("synthetic.sqlite")
      do {
        let queue = try DatabaseQueue(path: file.path)
        try queue.write { connection in
          try connection.execute(sql: "CREATE TABLE unrelated (marker INTEGER NOT NULL)")
          try connection.execute(sql: "INSERT INTO unrelated (marker) VALUES (42)")
        }
      }
      let original = try Data(contentsOf: file)
      do {
        var config = Configuration()
        config.readonly = true
        let queue = try DatabaseQueue(path: file.path, configuration: config)
        XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      }
      XCTAssertEqual(try Data(contentsOf: file), original)
    }

    func testBusyWriteFailsClosedAndCanBeRetried() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      let lockHolder = try DatabaseQueue(path: path)
      _ = try ProbeStore(queue: lockHolder, create: true)
      let retrying = try ProbeStore(queue: DatabaseQueue(path: path), create: false)
      let occurrence = UUID()
      XCTAssertTrue(try retrying.stage(occurrence))
      try lockHolder.write { _ in
        XCTAssertThrowsError(try retrying.completeStaged(occurrence, marker: 1))
      }
      XCTAssertEqual(try retrying.completeStaged(occurrence, marker: 2), .inserted)
      XCTAssertEqual(try retrying.completeStaged(occurrence, marker: 3), .existing(2))
    }

    func testStagedIntentSurvivesReopenAndCompletionIsAtomic() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      let first = UUID()
      let second = UUID()
      do {
        let store = try ProbeStore(queue: DatabaseQueue(path: path), create: true)
        XCTAssertTrue(try store.stage(first))
        XCTAssertFalse(try store.stage(second))
      }
      let store = try ProbeStore(queue: DatabaseQueue(path: path), create: false)
      XCTAssertEqual(try store.staged(), first)
      XCTAssertNil(try store.result(for: first))
      XCTAssertThrowsError(try store.completeStaged(second, marker: 9))
      XCTAssertThrowsError(try store.completeStaged(first, marker: 10, failBeforeCommit: true))
      XCTAssertEqual(try store.staged(), first)
      XCTAssertEqual(try store.completeStaged(first, marker: 20), .inserted)
      XCTAssertEqual(try store.result(for: first), 20)
      XCTAssertNil(try store.staged())
      XCTAssertFalse(try store.stage(first))
      XCTAssertTrue(try store.stage(second))
      XCTAssertEqual(try store.completeStaged(first, marker: 30), .existing(20))
      XCTAssertEqual(try store.staged(), second)
      XCTAssertEqual(try store.completeStaged(second, marker: 40), .inserted)
    }

    func testSnapshotRemainsConsistentWhenAnotherConnectionCommits() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      var config = Configuration()
      config.journalMode = .wal
      let reader = try ProbeStore(
        queue: DatabaseQueue(path: path, configuration: config), create: true)
      let writer = try ProbeStore(
        queue: DatabaseQueue(path: path, configuration: config), create: false)
      let occurrence = UUID()
      let invocation = ProbeStore.Invocation(attempt: UUID(), occurrence: occurrence, timestamp: 10)
      XCTAssertTrue(try writer.stage(occurrence))
      XCTAssertTrue(try writer.recordInvocation(invocation))

      let before = try reader.snapshot {
        guard try writer.completeStaged(occurrence, marker: 20) == .inserted else {
          throw ProbeStore.StoreError.unavailable
        }
      }
      XCTAssertEqual(before.staged, occurrence)
      XCTAssertEqual(before.observations, [.init(invocation: invocation, result: nil)])
      let after = try reader.snapshot()
      XCTAssertNil(after.staged)
      XCTAssertEqual(after.observations, [.init(invocation: invocation, result: 20)])
    }

    func testConcurrentStagingDoesNotReplaceExistingIntent() async throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      var config = Configuration()
      config.busyMode = .timeout(2)
      let first = try ProbeStore(
        queue: DatabaseQueue(path: path, configuration: config), create: true)
      let second = try ProbeStore(
        queue: DatabaseQueue(path: path, configuration: config), create: false)
      let ids = (0..<20).map { _ in UUID() }
      let results = try await withThrowingTaskGroup(of: Bool.self) { group in
        for (index, id) in ids.enumerated() {
          let store = index.isMultiple(of: 2) ? first : second
          group.addTask { try store.stage(id) }
        }
        var values: [Bool] = []
        for try await value in group { values.append(value) }
        return values
      }
      XCTAssertEqual(results.filter { $0 }.count, 1)
      let staged = try XCTUnwrap(first.staged())
      XCTAssertTrue(ids.contains(staged))
      XCTAssertEqual(try second.staged(), staged)
    }

    func testConcurrentWritersCreateOnlyOneResult() async throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      // This bounded wait is test configuration, not an iOS expiration policy.
      var config = Configuration()
      config.busyMode = .timeout(2)
      let first = try ProbeStore(
        queue: DatabaseQueue(path: path, configuration: config), create: true)
      let second = try ProbeStore(
        queue: DatabaseQueue(path: path, configuration: config), create: false)
      let occurrence = UUID()
      XCTAssertTrue(try first.stage(occurrence))
      let outcomes = try await withThrowingTaskGroup(of: ProbeStore.WriteResult.self) { group in
        for index in 0..<20 {
          let store = index.isMultiple(of: 2) ? first : second
          group.addTask { try store.completeStaged(occurrence, marker: Int64(index)) }
        }
        var results: [ProbeStore.WriteResult] = []
        for try await result in group { results.append(result) }
        return results
      }
      XCTAssertEqual(outcomes.filter { $0 == .inserted }.count, 1)
      let stored = outcomes.compactMap { result -> Int64? in
        if case .existing(let marker) = result { return marker }
        return nil
      }
      XCTAssertEqual(stored.count, 19)
      XCTAssertEqual(Set(stored).count, 1)
    }
  }
#endif
