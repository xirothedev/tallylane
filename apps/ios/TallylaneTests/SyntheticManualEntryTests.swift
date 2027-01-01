#if DEBUG
  @testable import Tallylane
  import XCTest

  @MainActor
  final class SyntheticManualEntryTests: XCTestCase {
    func testGroupingKeepsTheCaretBesideTheEditedDigit() {
      func caret(_ raw: String, _ offset: Int, _ formatted: String) -> Int {
        GroupedAmountField.caret(afterFormatting: raw, at: offset, to: formatted)
      }
      XCTAssertEqual(caret("1234", 4, "1.234"), 5)
      // Typing 9 after the 1 in 1.234.
      XCTAssertEqual(caret("19.234", 2, "19.234"), 2)
      XCTAssertEqual(caret("192.345", 2, "192.345"), 2)
      XCTAssertEqual(caret("1922.345", 3, "1.922.345"), 4)
      // Deleting a separator or the first digit.
      XCTAssertEqual(caret("1234", 1, "1.234"), 1)
      XCTAssertEqual(caret(".234", 0, "234"), 0)
      XCTAssertEqual(caret("-1234", 1, "-1.234"), 1)
    }
  }
#endif
