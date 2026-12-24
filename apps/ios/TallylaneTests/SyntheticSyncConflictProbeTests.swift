#if DEBUG
  import Foundation
  @testable import TallylanePrototype
  import XCTest

  final class SyntheticSyncConflictProbeTests: XCTestCase {
    func testAllChangeCombinationsHaveExplicitOutcomes() throws {
      let account = UUID()
      struct Case {
        var local: SyntheticSyncConflictProbe.Change
        var remote: SyntheticSyncConflictProbe.Change
        var expected: SyntheticSyncConflictProbe.Outcome
      }
      let cases: [Case] = [
        Case(local: .unchanged, remote: .unchanged, expected: .unchanged),
        Case(local: .edited, remote: .unchanged, expected: .inspectLocalEdit),
        Case(local: .unchanged, remote: .edited, expected: .inspectRemoteEdit),
        Case(local: .edited, remote: .edited, expected: .preserveBothForReview),
        Case(local: .deleted, remote: .unchanged, expected: .deletionPending),
        Case(local: .unchanged, remote: .deleted, expected: .deletionPending),
        Case(local: .deleted, remote: .deleted, expected: .deletionPending),
        Case(local: .deleted, remote: .edited, expected: .deletionWithConflictNotice),
        Case(local: .edited, remote: .deleted, expected: .deletionWithConflictNotice),
      ]
      XCTAssertEqual(cases.count, 9)
      for item in cases {
        let local = item.local
        let remote = item.remote
        let expected = item.expected
        XCTAssertEqual(
          try SyntheticSyncConflictProbe.classify(
            localAccount: account, remoteAccount: account, local: local, remote: remote),
          expected)
      }
    }

    func testMismatchedAccountsNeverProduceAnOutcome() {
      for local in SyntheticSyncConflictProbe.Change.allCases {
        for remote in SyntheticSyncConflictProbe.Change.allCases {
          XCTAssertThrowsError(
            try SyntheticSyncConflictProbe.classify(
              localAccount: UUID(), remoteAccount: UUID(), local: local, remote: remote)
          ) { XCTAssertEqual($0 as? SyntheticSyncConflictProbe.Error, .accountMismatch) }
        }
      }
    }
  }
#endif
