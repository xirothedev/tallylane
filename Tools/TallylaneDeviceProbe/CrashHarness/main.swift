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

  func run() throws {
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
    let marker = root.appendingPathComponent("owner")
    let database = root.appendingPathComponent("synthetic.sqlite")
    let claims = root.appendingPathComponent("synthetic-claims.sqlite")
    guard let occurrence = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456789"),
      let attempt = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456790")
    else { throw HarnessError.invalidInput }
    let invocation = ProbeStore.Invocation(attempt: attempt, occurrence: occurrence, timestamp: 100)

    if args[1] == "create" {
      guard mkdir(root.path, mode_t(S_IRWXU)) == 0 else { throw HarnessError.invalidInput }
      try Data("synthetic-only".utf8).write(to: marker, options: .withoutOverwriting)
      let store = try ProbeStore(queue: DatabaseQueue(path: database.path), create: true)
      _ = try ProbeSubmissionLedger(queue: DatabaseQueue(path: claims.path), create: true)
      guard try store.stage(occurrence), try store.recordInvocation(invocation) else {
        throw HarnessError.unexpectedState
      }
      print("SYNTHETIC_SETUP_OK")
      return
    }

    try requireDirectory(root)
    try requireFile(marker)
    try requireFile(database)
    guard try Data(contentsOf: marker) == Data("synthetic-only".utf8) else {
      throw HarnessError.invalidInput
    }
    if args[1] == "exit-after-claim" || args[1] == "verify-claim" {
      try requireFile(claims)
      let ledger = try ProbeSubmissionLedger(queue: DatabaseQueue(path: claims.path), create: false)
      if args[1] == "exit-after-claim" {
        guard try ledger.claim(attempt) else { throw HarnessError.unexpectedState }
        Darwin._exit(88)
      }
      guard try ledger.claimedID() == attempt, try !ledger.claim(attempt),
        try !ledger.claim(UUID())
      else { throw HarnessError.unexpectedState }
      print("ONE_SHOT_AFTER_PROCESS_EXIT_OK")
      return
    }
    let queue = try DatabaseQueue(path: database.path)
    let store = try ProbeStore(queue: queue, create: false)
    switch args[1] {
    case "exit-before-commit":
      _ = try store.completeStaged(occurrence, marker: 201, beforeCommit: { Darwin._exit(86) })
      throw HarnessError.unexpectedState
    case "verify-before":
      guard try store.staged() == occurrence, try store.invocations() == [invocation],
        try queue.read({ db in try String.fetchOne(db, sql: "PRAGMA integrity_check") }) == "ok"
      else { throw HarnessError.unexpectedState }
      print("ROLLBACK_AFTER_PROCESS_EXIT_OK")
    case "exit-after-commit":
      guard try store.completeStaged(occurrence, marker: 202) == .inserted else {
        throw HarnessError.unexpectedState
      }
      Darwin._exit(87)
    case "verify-after":
      guard try store.staged() == nil, try store.invocations() == [invocation],
        try store.completeStaged(occurrence, marker: 999) == .existing(202),
        try !store.stage(occurrence),
        try queue.read({ db in try String.fetchOne(db, sql: "PRAGMA integrity_check") }) == "ok"
      else { throw HarnessError.unexpectedState }
      let other = UUID()
      guard try store.stage(other), try store.completeStaged(other, marker: 303) == .inserted else {
        throw HarnessError.unexpectedState
      }
      print("IDEMPOTENCY_AFTER_PROCESS_EXIT_OK")
    default:
      throw HarnessError.invalidInput
    }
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
