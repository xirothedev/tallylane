import XCTest

@testable import TallylanePrototype

final class MemoryStoreTests: XCTestCase {
  private let now = Date(timeIntervalSinceReferenceDate: 1_000)

  func testGeneratedMemoryIsActiveAndDistinguishableFromUserContent() {
    var store = MemoryStore()

    let id = store.generate("Thích cà phê sáng", sourceIDs: ["chat-1"], at: now)

    XCTAssertNotNil(id)
    XCTAssertEqual(store.entry(id!)?.origin, .model)
    XCTAssertEqual(store.entry(id!)?.confirmedByUser, false)
    XCTAssertEqual(store.entry(id!)?.isEnabled, true)
  }

  func testUserEditConfirmsTheGeneratedEntryAndKeepsProvenance() {
    var store = MemoryStore()
    let id = store.generate("Sai", sourceIDs: [], at: now)!

    XCTAssertTrue(store.edit(id, content: "Đúng", at: now.addingTimeInterval(60)))

    XCTAssertEqual(store.entry(id)?.content, "Đúng")
    XCTAssertEqual(store.entry(id)?.confirmedByUser, true)
    XCTAssertEqual(store.entry(id)?.origin, .model)
  }

  func testDisabledMemoryIsKeptButNotActive() {
    var store = MemoryStore()
    let id = store.generate("Một", sourceIDs: [], at: now)!

    XCTAssertTrue(store.setEnabled(false, id: id))

    XCTAssertEqual(store.entry(id)?.isEnabled, false)
    XCTAssertTrue(store.active.isEmpty)
    XCTAssertEqual(store.entries.count, 1)
  }

  func testDeleteRemovesTheEntry() {
    var store = MemoryStore()
    let id = store.generate("Một", sourceIDs: [], at: now)!

    XCTAssertTrue(store.delete(id))

    XCTAssertNil(store.entry(id))
  }

  func testConsolidationMergesExactDuplicatesAndKeepsEverySource() {
    var store = MemoryStore()
    let first = store.generate("Thích cà phê sáng", sourceIDs: ["a"], at: now)!
    _ = store.generate("  thích cà phê sáng ", sourceIDs: ["b"], at: now.addingTimeInterval(10))

    let report = store.consolidate(at: now.addingTimeInterval(20))

    XCTAssertEqual(report.merged, 1)
    XCTAssertEqual(store.entries.count, 1)
    XCTAssertEqual(store.entry(first)?.sourceIDs.sorted(), ["a", "b"])
  }

  func testEmptyContentIsRejected() {
    var store = MemoryStore()
    XCTAssertNil(store.generate("   ", sourceIDs: [], at: now))
    XCTAssertTrue(store.entries.isEmpty)
  }
}
