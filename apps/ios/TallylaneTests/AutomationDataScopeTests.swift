#if canImport(Tallylane)
  import TallylanePrototype
  import XCTest

  @testable import Tallylane

  final class AutomationDataScopeTests: XCTestCase {
    func testAccountNumbersMatchTheServerRule() {
      XCTAssertEqual(AutomationDataScope.normalizedAccount("0123 4567-89"), "0123456789")
      XCTAssertEqual(AutomationDataScope.normalizedAccount("va-12"), "VA_12")
      XCTAssertNil(AutomationDataScope.normalizedAccount(" - "))
    }
  }
#endif
