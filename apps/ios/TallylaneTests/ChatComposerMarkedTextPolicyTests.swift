import XCTest

@testable import Tallylane

#if canImport(UIKit)
  import UIKit
#endif

@MainActor
final class ChatComposerMarkedTextPolicyTests: XCTestCase {
  #if canImport(UIKit)
    func testSetMarkedTextCreatesActiveCompositionAndUnmarkCommits() async {
      let textView = UITextView()
      textView.text = "hello "
      XCTAssertNil(textView.markedTextRange)
      textView.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
      XCTAssertNotNil(
        textView.markedTextRange, "setMarkedText should create active marked composition")
      XCTAssertEqual(textView.text, "hello あ")
      // Unmark commits the marked text as regular text (Apple docs: clears marked indication, leaving text).
      textView.unmarkText()
      XCTAssertNil(textView.markedTextRange)
      XCTAssertEqual(textView.text, "hello あ")
    }

    func testShouldBlockSendWhenMarkedTextActive() async {
      // Policy seam: send/reset must be blocked while marked text is active.
      XCTAssertTrue(ChatComposerTextView.shouldBlockSendOrReset(hasMarkedText: true))
      XCTAssertFalse(ChatComposerTextView.shouldBlockSendOrReset(hasMarkedText: false))
    }

    func testShouldDeferExternalResetWhenMarkedTextActive() async {
      XCTAssertFalse(
        ChatComposerTextView.shouldApplyExternalReset(
          isFirstResponder: true, tokenChanged: true, hasMarkedText: true))
      XCTAssertFalse(
        ChatComposerTextView.shouldApplyExternalReset(
          isFirstResponder: false, tokenChanged: true, hasMarkedText: true))
      XCTAssertTrue(
        ChatComposerTextView.shouldApplyExternalReset(
          isFirstResponder: true, tokenChanged: true, hasMarkedText: false))
      XCTAssertTrue(
        ChatComposerTextView.shouldApplyExternalReset(
          isFirstResponder: false, tokenChanged: true, hasMarkedText: false))
      XCTAssertFalse(
        ChatComposerTextView.shouldApplyExternalReset(
          isFirstResponder: true, tokenChanged: false, hasMarkedText: false))
    }

    func testContextSwitchWhileMarkedTextDefersAndPreservesOriginDraft() async {
      // Programmatic seam (not real IME): option 1 defers context switch until composition ends.
      let textView = UITextView()
      textView.text = "hello "
      textView.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
      XCTAssertNotNil(textView.markedTextRange)

      var activeContext = "A"
      var draftA = "hello "
      let draftB = ""
      var pendingSwitch: String?

      // User requests switch to B while marked.
      if textView.markedTextRange != nil {
        pendingSwitch = "B"
        // Do not switch activeContext/binding; keep draft ownership on A.
      } else {
        activeContext = "B"
      }
      XCTAssertEqual(activeContext, "A")
      XCTAssertEqual(pendingSwitch, "B")
      XCTAssertEqual(textView.text, "hello あ")

      // Composition commits.
      textView.unmarkText()
      XCTAssertNil(textView.markedTextRange)
      // Commit syncs to origin context.
      draftA = textView.text ?? ""
      if let pending = pendingSwitch {
        pendingSwitch = nil
        activeContext = pending
      }
      XCTAssertEqual(draftA, "hello あ")
      XCTAssertEqual(draftB, "")
      XCTAssertEqual(activeContext, "B")
    }

    func testPendingCloseDefersUntilMarkedTextEnds() async {
      let textView = UITextView()
      textView.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
      var pendingClose = false
      var didClose = false
      if textView.markedTextRange != nil {
        pendingClose = true
      } else {
        didClose = true
      }
      XCTAssertTrue(pendingClose)
      XCTAssertFalse(didClose)

      // Commit/cancel ends marked text -> pending close applies.
      textView.unmarkText()
      if textView.markedTextRange == nil && pendingClose {
        pendingClose = false
        didClose = true
      }
      XCTAssertTrue(didClose)
      XCTAssertFalse(pendingClose)
    }
  #endif
}
