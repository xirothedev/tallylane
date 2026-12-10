#if DEBUG
  import Foundation
  import XCTest
  @testable import TallylanePrototype

  final class SyntheticSyncConflictProbeTests: XCTestCase {
    func testAllChangeCombinationsHaveExplicitOutcomes() throws {
      let account = UUID()
      let cases:
        [(
          SyntheticSyncConflictProbe.Change, SyntheticSyncConflictProbe.Change,
          SyntheticSyncConflictProbe.Outcome
        )] = [
          (.unchanged, .unchanged, .unchanged),
          (.edited, .unchanged, .inspectLocalEdit),
          (.unchanged, .edited, .inspectRemoteEdit),
          (.edited, .edited, .preserveBothForReview),
          (.deleted, .unchanged, .deletionPending),
          (.unchanged, .deleted, .deletionPending),
          (.deleted, .deleted, .deletionPending),
          (.deleted, .edited, .deletionWithConflictNotice),
          (.edited, .deleted, .deletionWithConflictNotice),
        ]
      XCTAssertEqual(cases.count, 9)
      for (local, remote, expected) in cases {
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
