import SwiftUI
import UIKit
import XCTest

@testable import Tallylane

@MainActor
final class ChatComposerSyncTests: XCTestCase {
  func testMarkedTextIsNotCommittedAndFinalTextPrecedesUnblocking() async {
    let view = UITextView()
    view.text = "hello "
    var draft = "hello "
    var marked = false
    var events: [String] = []
    let draftBinding = Binding(
      get: { draft },
      set: {
        draft = $0
        events.append("draft")
      })
    let markedBinding = Binding(
      get: { marked },
      set: {
        marked = $0
        events.append($0 ? "marked" : "unblocked")
      })

    view.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
    XCTAssertNotNil(view.markedTextRange)
    ChatComposerTextView.syncComposition(
      from: view, text: draftBinding, hasMarkedText: markedBinding)
    XCTAssertTrue(marked)
    XCTAssertEqual(draft, "hello ")

    view.unmarkText()
    ChatComposerTextView.syncComposition(
      from: view, text: draftBinding, hasMarkedText: markedBinding)
    XCTAssertFalse(marked)
    XCTAssertEqual(draft, "hello あ")
    XCTAssertEqual(events, ["marked", "draft", "unblocked"])
  }
}
