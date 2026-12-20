#if DEBUG
  import Foundation
  import GRDB
  @testable import TallylaneDeviceProbe
  import XCTest

  @MainActor
  extension ProbeStoreTests {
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
      try queue.write { connection in
        try connection.execute(sql: "CREATE TABLE unrelated (value INTEGER)")
      }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: true))
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let table = try queue.read { connection in
        try String.fetchOne(
          connection, sql: "SELECT name FROM sqlite_master WHERE name = 'unrelated'")
      }
      XCTAssertEqual(table, "unrelated")
    }

    func testRejectsExtraObjectWhoseNameResemblesSQLiteInternalPrefix() throws {
      let queue = try DatabaseQueue()
      _ = try ProbeStore(queue: queue, create: true)
      try queue.write { connection in
        try connection.execute(sql: "CREATE TABLE sqliteX (value INTEGER)")
      }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let table = try queue.read { connection in
        try String.fetchOne(
          connection, sql: "SELECT name FROM sqlite_master WHERE name = 'sqliteX'")
      }
      XCTAssertEqual(table, "sqliteX")
    }

    func testOlderVersionIsRejectedWithoutMigrationOrDataChange() throws {
      let queue = try DatabaseQueue()
      try queue.write { connection in
        try connection.execute(
          sql:
            "CREATE TABLE diagnostic_results (occurrence TEXT PRIMARY KEY NOT NULL, marker "
            + "INTEGER NOT NULL)"
        )
        try connection.execute(
          sql: "INSERT INTO diagnostic_results (occurrence, marker) VALUES ('synthetic', 42)")
        try connection.execute(sql: "PRAGMA user_version = 1")
      }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let values = try queue.read { connection in
        (
          try Int.fetchOne(connection, sql: "PRAGMA user_version"),
          try Int.fetchOne(
            connection, sql: "SELECT marker FROM diagnostic_results WHERE occurrence = 'synthetic'")
        )
      }
      XCTAssertEqual(values.0, 1)
      XCTAssertEqual(values.1, 42)
    }

    func testVersionTwoIsRejectedWithoutMigration() throws {
      let queue = try DatabaseQueue()
      try queue.write { connection in
        try connection.execute(
          sql:
            "CREATE TABLE diagnostic_results (occurrence TEXT PRIMARY KEY NOT NULL, marker "
            + "INTEGER NOT NULL)"
        )
        try connection.execute(
          sql:
            "CREATE TABLE diagnostic_intent (slot INTEGER PRIMARY KEY CHECK (slot = 1), "
            + "occurrence TEXT NOT NULL UNIQUE)"
        )
        try connection.execute(sql: "PRAGMA user_version = 2")
      }
      XCTAssertThrowsError(try ProbeStore(queue: queue, create: false))
      let version = try queue.read { connection in
        try Int.fetchOne(connection, sql: "PRAGMA user_version")
      }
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

  }
#endif
