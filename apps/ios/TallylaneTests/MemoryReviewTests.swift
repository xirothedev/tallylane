import XCTest

@testable import TallylanePrototype

private struct FakeReviewer: MemoryReviewing {
  let decisions: [MemoryReviewDecision]

  func review(_ request: MemoryReviewRequest) throws -> [MemoryReviewDecision] {
    decisions
  }
}

final class MemoryReviewTests: XCTestCase {
  private let now = Date(timeIntervalSinceReferenceDate: 2_000)

  private func store(_ contents: [(String, Bool)]) -> (MemoryStore, [String]) {
    var store = MemoryStore()
    let ids = contents.compactMap { content, confirmed in
      let id = store.generate(content, sourceIDs: ["source-" + content], at: now)
      if confirmed, let id { _ = store.edit(id, content: content, at: now) }
      return id
    }
    return (store, ids)
  }

  func testReviewMergesTwoUnconfirmedEntriesAndKeepsSources() {
    var (store, ids) = self.store([("Thích cà phê", false), ("Thích uống cà phê", false)])

    let report = store.review(
      with: FakeReviewer(decisions: [.merge(keep: ids[0], remove: ids[1])]), at: now)

    XCTAssertEqual(report.merged, 1)
    XCTAssertEqual(store.entries.count, 1)
    XCTAssertEqual(store.entry(ids[0])?.sourceIDs.count, 2)
  }

  func testReviewNeverRemovesAUserConfirmedEntry() {
    var (store, ids) = self.store([("Thích cà phê", false), ("Không thích cà phê", true)])

    let report = store.review(
      with: FakeReviewer(decisions: [.merge(keep: ids[0], remove: ids[1])]), at: now)

    XCTAssertEqual(report.merged, 0)
    XCTAssertEqual(report.contradictions.count, 1)
    XCTAssertNotNil(store.entry(ids[1]))
  }

  func testReviewReportsContradictionsWithoutChangingEntries() {
    var (store, ids) = self.store([("Thích cà phê", false), ("Không thích cà phê", false)])

    let report = store.review(
      with: FakeReviewer(
        decisions: [.contradiction(keep: ids[0], other: ids[1], summary: "Sở thích mâu thuẫn")]),
      at: now)

    XCTAssertEqual(
      report.contradictions, [MemoryContradiction(ids: ids, summary: "Sở thích mâu thuẫn")])
    XCTAssertEqual(store.entries.count, 2)
  }

  func testRequestIsBoundedAndShowsProvenance() {
    var store = MemoryStore()
    let confirmed =
      store.generate("Đã xác nhận", sourceIDs: [], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()
    _ = store.edit(confirmed, content: "Đã xác nhận", at: now)
    for index in 0..<59 {
      _ = store.generate("Ghi nhớ \(index)", sourceIDs: [], at: now)
    }

    let request = MemoryReviewRequest(
      entries: store.entries.map {
        MemoryEntrySnapshot(id: $0.id, content: $0.content, confirmedByUser: $0.confirmedByUser)
      })

    XCTAssertEqual(request.entries.count, MemoryReviewRequest.maximumEntries)
    XCTAssertTrue(request.promptText.contains("user-confirmed"))
    XCTAssertTrue(request.promptText.contains("merge"))
    XCTAssertTrue(request.promptText.contains("contradiction"))
  }

  func testParserDropsUnknownIDsAndSelfMerges() {
    let json = Data(
      #"""
      {"decisions":[
        {"kind":"merge","keep":"a","remove":"a"},
        {"kind":"merge","keep":"a","remove":"ghost"},
        {"kind":"merge","keep":"a","remove":"b"},
        {"kind":"contradiction","keep":"a","other":"b","summary":"Mâu thuẫn"},
        {"kind":"distinct","ids":["a","b"]}
      ]}
      """#.utf8)

    let decisions = MemoryReviewParser.decisions(from: json, knownIDs: ["a", "b"])

    XCTAssertEqual(
      decisions,
      [
        .merge(keep: "a", remove: "b"),
        .contradiction(keep: "a", other: "b", summary: "Mâu thuẫn"),
        .distinct(ids: ["a", "b"]),
      ])
  }

  func testParserRejectsMalformedOutput() {
    XCTAssertEqual(MemoryReviewParser.decisions(from: Data("not json".utf8), knownIDs: ["a"]), [])
    XCTAssertEqual(
      MemoryReviewParser.decisions(from: Data(#"{"decisions":"no"}"#.utf8), knownIDs: ["a"]), [])
  }
}
