#if DEBUG && os(macOS)
  import Darwin
  import Foundation
  import GRDB
  @testable import TallylaneDeviceProbe

  enum HarnessError: Error { case invalidInput, unexpectedState }

  func requireDirectory(_ url: URL) throws {
    var info = stat()
    guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else {
      throw HarnessError.invalidInput
    }
  }

  func requireFile(_ url: URL) throws {
    var info = stat()
    guard lstat(url.path, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else {
      throw HarnessError.invalidInput
    }
  }

  struct HarnessRun {
    let command: String
    let root: URL
    let marker: URL
    let database: URL
    let claims: URL
    let occurrence: UUID
    let attempt: UUID
    let invocation: ProbeStore.Invocation
  }

  func preparedRun() throws -> HarnessRun {
    let args = CommandLine.arguments
    guard args.count == 3,
      ProcessInfo.processInfo.environment["TALLYLANE_SYNTHETIC_CRASH_TEST"] == "YES"
    else { throw HarnessError.invalidInput }
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
      .standardizedFileURL
    let parent = cwd.appendingPathComponent("LocalExports", isDirectory: true).standardizedFileURL
    let root = URL(fileURLWithPath: args[2], isDirectory: true).standardizedFileURL
    let prefix = "DeviceProbeCrash-"
    guard root.deletingLastPathComponent().standardizedFileURL == parent,
      root.lastPathComponent.hasPrefix(prefix),
      UUID(uuidString: String(root.lastPathComponent.dropFirst(prefix.count))) != nil
    else { throw HarnessError.invalidInput }
    try requireDirectory(parent)
    guard let occurrence = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456789"),
      let attempt = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456790")
    else { throw HarnessError.invalidInput }
    return HarnessRun(
      command: args[1], root: root, marker: root.appendingPathComponent("owner"),
      database: root.appendingPathComponent("synthetic.sqlite"),
      claims: root.appendingPathComponent("synthetic-claims.sqlite"), occurrence: occurrence,
      attempt: attempt,
      invocation: ProbeStore.Invocation(attempt: attempt, occurrence: occurrence, timestamp: 100))
  }

  func createRun(_ run: HarnessRun) throws {
    guard mkdir(run.root.path, mode_t(S_IRWXU)) == 0 else { throw HarnessError.invalidInput }
    try Data("synthetic-only".utf8).write(to: run.marker, options: .withoutOverwriting)
    let store = try ProbeStore(queue: DatabaseQueue(path: run.database.path), create: true)
    _ = try ProbeSubmissionLedger(queue: DatabaseQueue(path: run.claims.path), create: true)
    guard try store.stage(run.occurrence), try store.recordInvocation(run.invocation) else {
      throw HarnessError.unexpectedState
    }
    print("SYNTHETIC_SETUP_OK")
  }

  func verifyOwnedRoot(_ run: HarnessRun) throws {
    try requireDirectory(run.root)
    try requireFile(run.marker)
    try requireFile(run.database)
    guard try Data(contentsOf: run.marker) == Data("synthetic-only".utf8) else {
      throw HarnessError.invalidInput
    }
  }

  func runClaimCommand(_ run: HarnessRun) throws {
    try requireFile(run.claims)
    let ledger = try ProbeSubmissionLedger(
      queue: DatabaseQueue(path: run.claims.path), create: false)
    if run.command == "exit-after-claim" {
      guard try ledger.claim(run.attempt) else { throw HarnessError.unexpectedState }
      Darwin._exit(88)
    }
    guard try ledger.claimedID() == run.attempt, try !ledger.claim(run.attempt),
      try !ledger.claim(UUID())
    else { throw HarnessError.unexpectedState }
    print("ONE_SHOT_AFTER_PROCESS_EXIT_OK")
  }

  func integrityIsOK(_ queue: DatabaseQueue) throws -> Bool {
    try queue.read({ connection in
      try String.fetchOne(connection, sql: "PRAGMA integrity_check")
    }) == "ok"
  }

  func runStoreCommand(_ run: HarnessRun) throws {
    let queue = try DatabaseQueue(path: run.database.path)
    let store = try ProbeStore(queue: queue, create: false)
    switch run.command {
    case "exit-before-commit":
      _ = try store.completeStaged(run.occurrence, marker: 201, beforeCommit: { Darwin._exit(86) })
      throw HarnessError.unexpectedState
    case "verify-before":
      guard try store.staged() == run.occurrence, try store.invocations() == [run.invocation],
        try integrityIsOK(queue)
      else { throw HarnessError.unexpectedState }
      print("ROLLBACK_AFTER_PROCESS_EXIT_OK")
    case "exit-after-commit":
      guard try store.completeStaged(run.occurrence, marker: 202) == .inserted else {
        throw HarnessError.unexpectedState
      }
      Darwin._exit(87)
    case "verify-after":
      try verifyCompletedRun(run, store: store, queue: queue)
    default:
      throw HarnessError.invalidInput
    }
  }

  func verifyCompletedRun(_ run: HarnessRun, store: ProbeStore, queue: DatabaseQueue) throws {
    guard try store.staged() == nil, try store.invocations() == [run.invocation],
      try store.completeStaged(run.occurrence, marker: 999) == .existing(202),
      try !store.stage(run.occurrence),
      try integrityIsOK(queue)
    else { throw HarnessError.unexpectedState }
    let other = UUID()
    guard try store.stage(other), try store.completeStaged(other, marker: 303) == .inserted else {
      throw HarnessError.unexpectedState
    }
    print("IDEMPOTENCY_AFTER_PROCESS_EXIT_OK")
  }

  func run() throws {
    let run = try preparedRun()
    if run.command == "create" {
      try createRun(run)
      return
    }
    try verifyOwnedRoot(run)
    if run.command == "exit-after-claim" || run.command == "verify-claim" {
      try runClaimCommand(run)
      return
    }
    try runStoreCommand(run)
  }

  do {
    try run()
  } catch {
    // Never emit paths, SQL, or raw errors.
    print("SYNTHETIC_HARNESS_FAILED")
    Darwin.exit(1)
  }
#else
  print("Synthetic crash harness is unavailable in this build.")
#endif
