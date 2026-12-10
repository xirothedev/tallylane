import XCTest

@testable import TallylanePrototype

final class SyntheticCodeBrokerTests: XCTestCase {
  func testEachToolRequiresItsOwnGrant() throws {
    var broker = SyntheticCodeBroker(grants: [.list], callLimit: 3)
    XCTAssertEqual(
      try broker.call(.list),
      .records([
        .init(id: "a", amount: 120), .init(id: "b", amount: 80),
      ]))
    XCTAssertThrowsError(try broker.call(.sum(ids: ["a"]))) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .notAuthorized)
    }
  }

  func testSumRequiresKnownUniqueRecordsAndCountsDeniedCalls() throws {
    var broker = SyntheticCodeBroker(grants: [.sum], callLimit: 3)
    XCTAssertThrowsError(try broker.call(.sum(ids: ["a", "a"]))) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .invalidArguments)
    }
    XCTAssertThrowsError(try broker.call(.sum(ids: ["missing"]))) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .invalidArguments)
    }
    XCTAssertEqual(try broker.call(.sum(ids: ["a", "b"])), .total(200))
    XCTAssertThrowsError(try broker.call(.sum(ids: ["a"]))) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .budgetExceeded)
    }
  }

  func testDeniedCallsConsumeTheRunBudget() throws {
    var broker = SyntheticCodeBroker(grants: [.list], callLimit: 1)
    XCTAssertThrowsError(try broker.call(.sum(ids: ["a"]))) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .notAuthorized)
    }
    XCTAssertThrowsError(try broker.call(.list)) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .budgetExceeded)
    }
  }

  func testComponentUsesOnlyTheLastValidatedBrokerTotal() throws {
    var broker = SyntheticCodeBroker(grants: [.sum, .showTotal], callLimit: 5)
    XCTAssertThrowsError(try broker.call(.showTotal)) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .invalidArguments)
    }
    XCTAssertEqual(try broker.call(.sum(ids: ["a", "b"])), .total(200))
    XCTAssertEqual(
      try broker.call(.showTotal),
      .component(.init(total: 200, sourceIDs: ["a", "b"])))
    XCTAssertThrowsError(try broker.call(.sum(ids: ["missing"])))
    XCTAssertThrowsError(try broker.call(.showTotal)) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .invalidArguments)
    }
  }

  func testComponentNeedsItsOwnGrant() throws {
    var broker = SyntheticCodeBroker(grants: [.sum], callLimit: 2)
    XCTAssertEqual(try broker.call(.sum(ids: ["a"])), .total(120))
    XCTAssertThrowsError(try broker.call(.showTotal)) {
      XCTAssertEqual($0 as? SyntheticCodeBroker.Failure, .notAuthorized)
    }
  }
}
