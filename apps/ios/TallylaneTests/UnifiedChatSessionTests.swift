import XCTest

@testable import TallylanePrototype

final class UnifiedChatSessionTests: XCTestCase {
  func testContextProposalPreservesDraftAndRequiresExplicitReplacement() {
    var session = UnifiedChatSession()
    session.draft = "unfinished"
    XCTAssertEqual(session.proposeAttachment(.work("a")), .attached)
    XCTAssertEqual(session.proposeAttachment(.inbox("b")), .replacementRequiresConfirmation)
    XCTAssertEqual(session.draft, "unfinished")
    XCTAssertEqual(session.attachment, .work("a"))
    XCTAssertFalse(session.send())
    XCTAssertTrue(session.turns.isEmpty)
    session.resolveReplacement(accept: false)
    XCTAssertEqual(session.attachment, .work("a"))
    XCTAssertTrue(session.send())
    XCTAssertEqual(session.turns.first?.attachment, .work("a"))
    XCTAssertEqual(session.turns.first?.text, "unfinished")
  }

  func testConfirmedReplacementIsRecordedPerTurnAndRemoveDoesNotDeleteHistory() {
    var session = UnifiedChatSession()
    session.draft = "first"
    session.proposeAttachment(.work("a"))
    session.proposeAttachment(.inbox("b"))
    session.resolveReplacement(accept: true)
    XCTAssertTrue(session.send())
    session.draft = "second"
    session.proposeAttachment(.work("c"))
    session.removeAttachment()
    XCTAssertTrue(session.send())
    XCTAssertEqual(session.turns.count, 2)
    XCTAssertEqual(session.turns[0].attachment, .inbox("b"))
    XCTAssertNil(session.turns[1].attachment)
  }

  func testInvalidSendAndInvalidAttachmentDoNotDiscardDraftOrContext() {
    var session = UnifiedChatSession()
    session.draft = "   "
    session.proposeAttachment(.work("a"))
    XCTAssertEqual(session.proposeAttachment(.general), .invalid)
    XCTAssertEqual(session.proposeAttachment(.work("a")), .unchanged)
    XCTAssertFalse(session.send())
    XCTAssertEqual(session.draft, "   ")
    XCTAssertEqual(session.attachment, .work("a"))
    session.draft = String(repeating: "x", count: 2_001)
    XCTAssertFalse(session.send())
    XCTAssertEqual(session.draft.count, 2_001)
    XCTAssertEqual(session.attachment, .work("a"))
  }
}
