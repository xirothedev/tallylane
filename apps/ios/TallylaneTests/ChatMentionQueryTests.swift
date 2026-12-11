import XCTest

@testable import TallylanePrototype

final class ChatMentionQueryTests: XCTestCase {
  func testTrailingMentionKeepsOtherDraftTextAndSupportsSearchWithSpaces() throws {
    let query = try XCTUnwrap(ChatMentionQuery(draft: "Xem giúp @tiền nhà"))
    XCTAssertEqual(query.search, "tiền nhà")
    XCTAssertEqual(query.draftWithoutMention, "Xem giúp ")
  }

  func testEmailAddressDoesNotOpenMentionSelector() {
    XCTAssertNil(ChatMentionQuery(draft: "Gửi tới user@example.com"))
  }
}
