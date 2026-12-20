import XCTest

@testable import TallylanePrototype

final class MemoryStoreTests: XCTestCase {
  private let now = Date(timeIntervalSinceReferenceDate: 1_000)

  func testGeneratedMemoryIsActiveAndDistinguishableFromUserContent() {
    var store = MemoryStore()

    let id = store.generate("Thích cà phê sáng", sourceIDs: ["chat-1"], at: now)

    XCTAssertNotNil(id)
    guard let id else { return XCTFail("expected a generated memory id") }
    XCTAssertEqual(store.entry(id)?.origin, .model)
    XCTAssertEqual(store.entry(id)?.confirmedByUser, false)
    XCTAssertEqual(store.entry(id)?.isEnabled, true)
  }

  func testUserEditConfirmsTheGeneratedEntryAndKeepsProvenance() {
    var store = MemoryStore()
    let id =
      store.generate("Sai", sourceIDs: [], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    XCTAssertTrue(store.edit(id, content: "Đúng", at: now.addingTimeInterval(60)))

    XCTAssertEqual(store.entry(id)?.content, "Đúng")
    XCTAssertEqual(store.entry(id)?.confirmedByUser, true)
    XCTAssertEqual(store.entry(id)?.origin, .model)
  }

  func testDisabledMemoryIsKeptButNotActive() {
    var store = MemoryStore()
    let id =
      store.generate("Một", sourceIDs: [], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    XCTAssertTrue(store.setEnabled(false, id: id))

    XCTAssertEqual(store.entry(id)?.isEnabled, false)
    XCTAssertTrue(store.active.isEmpty)
    XCTAssertEqual(store.entries.count, 1)
  }

  func testDeleteRemovesTheEntry() {
    var store = MemoryStore()
    let id =
      store.generate("Một", sourceIDs: [], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    XCTAssertTrue(store.delete(id))

    XCTAssertNil(store.entry(id))
  }

  func testConsolidationMergesExactDuplicatesAndKeepsEverySource() {
    var store = MemoryStore()
    let first =
      store.generate("Thích cà phê sáng", sourceIDs: ["a"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()
    _ = store.generate("  thích cà phê sáng ", sourceIDs: ["b"], at: now.addingTimeInterval(10))

    let report = store.consolidate(at: now.addingTimeInterval(20))

    XCTAssertEqual(report.merged, 1)
    XCTAssertEqual(store.entries.count, 1)
    XCTAssertEqual(store.entry(first)?.sourceIDs.sorted(), ["a", "b"])
  }

  func testDisablingRememberingStopsNewMemoriesAndRetrievalButKeepsEntries() {
    var store = MemoryStore()
    _ = store.generate("Một", sourceIDs: [], at: now)

    store.setRememberingEnabled(false)

    XCTAssertNil(store.generate("Hai", sourceIDs: [], at: now))
    XCTAssertTrue(store.retrievable.isEmpty)
    XCTAssertEqual(store.entries.count, 1)
  }

  func testForgetDeletesTheEntryAndReportsWhetherSourcesCouldRegenerateIt() {
    var store = MemoryStore()
    let id =
      store.generate("Một", sourceIDs: ["chat-1"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    let report = store.forget(id)

    XCTAssertEqual(report, MemoryStore.ForgetReport(deleted: true, regenerableFromSources: true))
    XCTAssertNil(store.entry(id))
  }

  func testDeletingConversationsWithMemoryRemovesOnlyTheirDerivedEntries() {
    var store = MemoryStore()
    let fromFirst =
      store.generate("A", sourceIDs: ["chat-1"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()
    let fromSecond =
      store.generate("B", sourceIDs: ["chat-2"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    let removed = store.deleteDerived(from: ["chat-1"], includingMemory: true)

    XCTAssertEqual(removed, 1)
    XCTAssertNil(store.entry(fromFirst))
    XCTAssertNotNil(store.entry(fromSecond))
  }

  func testDeletingHistoryOnlyKeepsMemoryByDefault() {
    var store = MemoryStore()
    let id =
      store.generate("A", sourceIDs: ["chat-1"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    let removed = store.deleteDerived(from: ["chat-1"])

    XCTAssertEqual(removed, 0)
    XCTAssertNotNil(store.entry(id))
  }

  func testDeletingHistoryWithoutMemoryKeepsMemory() {
    var store = MemoryStore()
    let id =
      store.generate("A", sourceIDs: ["chat-1"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    let removed = store.deleteDerived(from: ["chat-1"], includingMemory: false)

    XCTAssertEqual(removed, 0)
    XCTAssertNotNil(store.entry(id))
  }

  func testForgetCountsOnlySourcesThatStillExist() {
    var store = MemoryStore()
    let id =
      store.generate("Một", sourceIDs: ["chat-1"], at: now)
      ?? { preconditionFailure("expected a generated memory id") }()

    let report = store.forget(id, existingSourceIDs: ["chat-2"])

    XCTAssertEqual(report, MemoryStore.ForgetReport(deleted: true, regenerableFromSources: false))
  }

  func testEmptyContentIsRejected() {
    var store = MemoryStore()
    XCTAssertNil(store.generate("   ", sourceIDs: [], at: now))
    XCTAssertTrue(store.entries.isEmpty)
  }
}
