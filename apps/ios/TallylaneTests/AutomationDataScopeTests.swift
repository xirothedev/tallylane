import TallylanePrototype
import XCTest

final class AutomationDataScopeTests: XCTestCase {
  func testAccountNumbersMatchTheServerRule() {
    XCTAssertEqual(AutomationDataScope.normalizedAccount("0123 4567-89"), "0123456789")
    XCTAssertEqual(AutomationDataScope.normalizedAccount("va-12"), "VA_12")
    XCTAssertNil(AutomationDataScope.normalizedAccount(" - "))
  }

  func testAccountsSharingTheirLastDigitsStayDistinct() {
    let first = account("0011231234")
    let second = account("0099991234")
    let otherBank = account("0055551234", bank: "VCB")
    let all = [AutomationDataScope.allTransactions, first, second, otherBank]
    XCTAssertEqual(first.maskedAccount(among: all), "••31234")
    XCTAssertEqual(second.maskedAccount(among: all), "••91234")
    XCTAssertEqual(otherBank.maskedAccount(among: all), "••1234")
  }

  func testShortAccountNumbersAreNotMasked() {
    XCTAssertEqual(account("42").maskedAccount(among: []), "42")
    XCTAssertEqual(account("1234").maskedAccount(among: [account("991234")]), "1234")
    XCTAssertEqual(account("991234").maskedAccount(among: [account("1234")]), "••91234")
    XCTAssertNil(AutomationDataScope.allTransactions.maskedAccount(among: []))
  }

  @MainActor
  func testAnAccountThatCannotMatchATransactionIsRefused() throws {
    let store = PrototypeStore()
    let id = try XCTUnwrap(
      store.appendAutomationDraft(title: "Weekly look", instructions: "Summarize the week"))
    var configuration = try XCTUnwrap(store.item(id)?.automation)
    configuration.dataScope = account("")
    XCTAssertFalse(
      store.editAutomation(id, title: "Weekly look", configuration: configuration, sourceIDs: []))
    XCTAssertNil(store.item(id)?.automation?.dataScope)
  }

  private func account(_ number: String, bank: String? = "MB") -> AutomationDataScope {
    .bankAccount(bankCode: bank, accountNumber: number)
  }
}
