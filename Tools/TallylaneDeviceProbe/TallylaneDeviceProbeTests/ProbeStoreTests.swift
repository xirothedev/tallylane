#if DEBUG
  import Foundation
  import GRDB
  import XCTest
  @testable import TallylaneDeviceProbe

  @MainActor
  final class ProbeStoreTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("tallylane-probe-test-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
      return directory
    }

    func testCommitSurvivesReopeningAndKeepsFirstMarker() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      let occurrence = UUID()
      do {
        let store = try ProbeStore(queue: DatabaseQueue(path: path), create: true)
        XCTAssertTrue(try store.stage(occurrence))
        XCTAssertEqual(try store.completeStaged(occurrence, marker: 10), .inserted)
      }
      let reopened = try ProbeStore(queue: DatabaseQueue(path: path), create: false)
      XCTAssertEqual(try reopened.completeStaged(occurrence, marker: 20), .existing(10))
      let another = UUID()
      XCTAssertTrue(try reopened.stage(another))
      XCTAssertEqual(try reopened.completeStaged(another, marker: 30), .inserted)
    }

    func testFailureBeforeCommitRollsBackAndAllowsRetry() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      XCTAssertThrowsError(try store.completeStaged(occurrence, marker: 1, failBeforeCommit: true))
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 2), .inserted)
      XCTAssertEqual(try store.completeStaged(occurrence, marker: 3), .existing(2))
    }

    func testRejectsUnrelatedOrUnexpectedSchemaWithoutChangingIt() throws {
      let queue = try DatabaseQueue()
      try queue.write { db in try db.execute(sql: "CREATE TABLE unrelated (value INTEGER)") }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: true))
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let table = try queue.read { db in
        try String.fetchOne(db, sql: "SELECT name FROM sqlite_master WHERE name = 'unrelated'")
      }
      XCTAssertEqual(table, "unrelated")
    }

    func testRejectsExtraObjectWhoseNameResemblesSQLiteInternalPrefix() throws {
      let queue = try DatabaseQueue()
      _ = try ProbeStore(queue: queue, create: true)
      try queue.write { db in try db.execute(sql: "CREATE TABLE sqliteX (value INTEGER)") }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let table = try queue.read { db in
        try String.fetchOne(db, sql: "SELECT name FROM sqlite_master WHERE name = 'sqliteX'")
      }
      XCTAssertEqual(table, "sqliteX")
    }

    func testOlderVersionIsRejectedWithoutMigrationOrDataChange() throws {
      let queue = try DatabaseQueue()
      try queue.write { db in
        try db.execute(
          sql:
            "CREATE TABLE diagnostic_results (occurrence TEXT PRIMARY KEY NOT NULL, marker INTEGER NOT NULL)"
        )
        try db.execute(
          sql: "INSERT INTO diagnostic_results (occurrence, marker) VALUES ('synthetic', 42)")
        try db.execute(sql: "PRAGMA user_version = 1")
      }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let values = try queue.read { db in
        (
          try Int.fetchOne(db, sql: "PRAGMA user_version"),
          try Int.fetchOne(
            db, sql: "SELECT marker FROM diagnostic_results WHERE occurrence = 'synthetic'")
        )
      }
      XCTAssertEqual(values.0, 1)
      XCTAssertEqual(values.1, 42)
    }

    func testVersionTwoIsRejectedWithoutMigration() throws {
      let queue = try DatabaseQueue()
      try queue.write { db in
        try db.execute(
          sql:
            "CREATE TABLE diagnostic_results (occurrence TEXT PRIMARY KEY NOT NULL, marker INTEGER NOT NULL)"
        )
        try db.execute(
          sql:
            "CREATE TABLE diagnostic_intent (slot INTEGER PRIMARY KEY CHECK (slot = 1), occurrence TEXT NOT NULL UNIQUE)"
        )
        try db.execute(sql: "PRAGMA user_version = 2")
      }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let version = try queue.read { db in try Int.fetchOne(db, sql: "PRAGMA user_version") }
      XCTAssertEqual(version, 2)
    }

    func testInvocationIsDurableIdempotentAndBoundToKnownOccurrence() throws {
      let directory = try temporaryDirectory()
      defer { try? FileManager.default.removeItem(at: directory) }
      let path = directory.appendingPathComponent("synthetic.sqlite").path
      let occurrence = UUID()
      let attempt = UUID()
      let invocation = ProbeStore.Invocation(
        attempt: attempt, occurrence: occurrence, timestamp: 100)
      do {
        let store = try ProbeStore(queue: DatabaseQueue(path: path), create: true)
        XCTAssertThrowsError(try store.recordInvocation(invocation))
        XCTAssertTrue(try store.stage(occurrence))
        XCTAssertTrue(try store.recordInvocation(invocation))
        XCTAssertFalse(try store.recordInvocation(invocation))
        XCTAssertThrowsError(
          try store.recordInvocation(
            .init(attempt: attempt, occurrence: occurrence, timestamp: 101)))
        XCTAssertEqual(try store.completeStaged(occurrence, marker: 200), .inserted)
      }
      let reopened = try ProbeStore(queue: DatabaseQueue(path: path), create: false)
      XCTAssertEqual(try reopened.invocations(), [invocation])
      let retry = ProbeStore.Invocation(attempt: UUID(), occurrence: occurrence, timestamp: 300)
      XCTAssertTrue(try reopened.recordInvocation(retry))
      XCTAssertEqual(try reopened.invocations(), [retry, invocation])
    }

    func testInvocationListIsBoundedAndOrdered() throws {
      let store = try ProbeStore(queue: DatabaseQueue(), create: true)
      let occurrence = UUID()
      XCTAssertTrue(try store.stage(occurrence))
      for timestamp in 0..<102 {
        let event = ProbeStore.Invocation(
          attempt: UUID(), occurrence: occurrence, timestamp: Int64(timestamp))
        XCTAssertTrue(try store.recordInvocation(event))
      }
      let observations = try store.invocations()
      XCTAssertEqual(observations.count, 100)
      XCTAssertEqual(observations.first?.timestamp, 101)
      XCTAssertEqual(observations.last?.timestamp, 2)
    }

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
        try queue.write { db in
          try db.execute(sql: "CREATE TABLE unrelated (marker INTEGER NOT NULL)")
          try db.execute(sql: "INSERT INTO unrelated (marker) VALUES (42)")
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
