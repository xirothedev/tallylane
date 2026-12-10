import XCTest

@testable import Tallylane

#if canImport(UIKit)
  import UIKit
#endif

@MainActor
final class ChatComposerMarkedTextPolicyTests: XCTestCase {
  #if canImport(UIKit)
    func testSetMarkedTextCreatesActiveCompositionAndUnmarkCommits() async {
      let tv = UITextView()
      tv.text = "hello "
      XCTAssertNil(tv.markedTextRange)
      tv.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
      XCTAssertNotNil(tv.markedTextRange, "setMarkedText should create active marked composition")
      XCTAssertEqual(tv.text, "hello あ")
      // Unmark commits the marked text as regular text (Apple docs: clears marked indication, leaving text).
      tv.unmarkText()
      XCTAssertNil(tv.markedTextRange)
      XCTAssertEqual(tv.text, "hello あ")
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
      let tv = UITextView()
      tv.text = "hello "
      tv.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
      XCTAssertNotNil(tv.markedTextRange)

      var activeContext = "A"
      var draftA = "hello "
      let draftB = ""
      var pendingSwitch: String? = nil

      // User requests switch to B while marked.
      if tv.markedTextRange != nil {
        pendingSwitch = "B"
        // Do not switch activeContext/binding; keep draft ownership on A.
      } else {
        activeContext = "B"
      }
      XCTAssertEqual(activeContext, "A")
      XCTAssertEqual(pendingSwitch, "B")
      XCTAssertEqual(tv.text, "hello あ")

      // Composition commits.
      tv.unmarkText()
      XCTAssertNil(tv.markedTextRange)
      // Commit syncs to origin context.
      draftA = tv.text ?? ""
      if let pending = pendingSwitch {
        pendingSwitch = nil
        activeContext = pending
      }
      XCTAssertEqual(draftA, "hello あ")
      XCTAssertEqual(draftB, "")
      XCTAssertEqual(activeContext, "B")
    }

    func testPendingCloseDefersUntilMarkedTextEnds() async {
      let tv = UITextView()
      tv.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
      var pendingClose = false
      var didClose = false
      if tv.markedTextRange != nil {
        pendingClose = true
      } else {
        didClose = true
      }
      XCTAssertTrue(pendingClose)
      XCTAssertFalse(didClose)

      // Commit/cancel ends marked text -> pending close applies.
      tv.unmarkText()
      if tv.markedTextRange == nil && pendingClose {
        pendingClose = false
        didClose = true
      }
      XCTAssertTrue(didClose)
      XCTAssertFalse(pendingClose)
    }
  #endif
}
