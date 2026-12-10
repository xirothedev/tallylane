import Foundation
import XCTest

@testable import TallylanePrototype

@MainActor
final class ChatGreetingStoreTests: XCTestCase {
  func testDailyGreetingMarkerSurvivesNewStoreWithoutPersistingMessages() async throws {
    let suite = "dev.xirothedev.tallylane.test.\(UUID().uuidString)"
    let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { preferences.removePersistentDomain(forName: suite) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 7 * 60 * 60))
    let first = Date(timeIntervalSince1970: 1_704_042_000)

    let one = PrototypeStore(preferences: preferences, preferencesDomain: suite)
    XCTAssertTrue(one.visitMainChat(at: first, calendar: calendar))
    XCTAssertFalse(one.visitMainChat(at: first.addingTimeInterval(60), calendar: calendar))
    XCTAssertEqual(one.messages.count, 1)
    let two = PrototypeStore(preferences: preferences, preferencesDomain: suite)
    XCTAssertTrue(two.messages.isEmpty)
    XCTAssertFalse(two.visitMainChat(at: first.addingTimeInterval(120), calendar: calendar))
    let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: first))
    XCTAssertTrue(two.visitMainChat(at: tomorrow, calendar: calendar))
    XCTAssertEqual(two.messages.count, 1)
    let domain = try XCTUnwrap(preferences.persistentDomain(forName: suite))
    XCTAssertEqual(domain.keys.sorted(), ["dev.xirothedev.tallylane.prototype.lastGreeting"])
    XCTAssertNotNil(domain["dev.xirothedev.tallylane.prototype.lastGreeting"] as? Date)
  }

  func testSubmittingANewQuestionClearsTheOlderUnfinishedOffer() async throws {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    let first = try XCTUnwrap(
      ChatQuestion(
        id: "first", prompt: "Lần đầu?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    let second = try XCTUnwrap(
      ChatQuestion(
        id: "second", prompt: "Lần hai?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.visitMainChat(at: start))
    XCTAssertTrue(store.startQuestions([first], at: start))
    XCTAssertTrue(store.closeQuestions(at: start))
    XCTAssertNotNil(store.unfinishedQuestionFlow)
    XCTAssertTrue(store.startQuestions([second], at: start.addingTimeInterval(60)))
    XCTAssertNil(store.unfinishedQuestionFlow)
    XCTAssertTrue(store.selectQuestionOption("week", at: start.addingTimeInterval(61)))
    XCTAssertTrue(store.submitQuestions(at: start.addingTimeInterval(62)))
    XCTAssertNil(store.unfinishedQuestionFlow)
    XCTAssertFalse(store.visitMainChat(at: start.addingTimeInterval(2_000)))
  }

  func testUnfinishedQuestionOffersFreshCardWithoutSubmittingOldAnswers() async throws {
    let store = PrototypeStore()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
    let start = Date(timeIntervalSince1970: 1_000)
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "when", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.visitMainChat(at: start, calendar: calendar))
    XCTAssertTrue(store.startQuestions([question], at: start))
    XCTAssertTrue(store.selectQuestionOption("week", at: start))
    XCTAssertTrue(store.closeQuestions(at: start))
    XCTAssertFalse(store.visitMainChat(at: start.addingTimeInterval(1_799), calendar: calendar))
    XCTAssertTrue(store.visitMainChat(at: start.addingTimeInterval(1_800), calendar: calendar))
    guard case .greeting(let greeting) = store.messages.last?.content,
      let id = greeting.continuationID
    else { return XCTFail("Expected an unfinished-work offer") }
    XCTAssertTrue(store.canContinueQuestions(id: id))
    XCTAssertTrue(store.continueQuestions(id: id, at: start.addingTimeInterval(1_800)))
    XCTAssertEqual(store.questionFlow?.selectedOptionIDs, [])
    XCTAssertFalse(store.canContinueQuestions(id: id))
    XCTAssertFalse(store.submitQuestions(at: start.addingTimeInterval(1_801)))
    XCTAssertFalse(
      store.messages.contains { if case .questionAnswers = $0.content { true } else { false } })
  }

  func testClosingAutomationQuestionDoesNotOfferItInMainChat() async throws {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "when", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.visitMainChat(at: start, calendar: Calendar(identifier: .gregorian)))
    XCTAssertTrue(store.startQuestions([question], automationID: "rent-draft", at: start))
    XCTAssertTrue(store.closeQuestions(automationID: "rent-draft", at: start))
    XCTAssertFalse(
      store.visitMainChat(
        at: start.addingTimeInterval(1_800), calendar: Calendar(identifier: .gregorian)))
  }

  func testMissingPreferenceDomainDoesNotWriteMarker() async throws {
    let suite = "dev.xirothedev.tallylane.test.\(UUID().uuidString)"
    let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { preferences.removePersistentDomain(forName: suite) }
    let before = preferences.persistentDomain(forName: suite) ?? [:]
    let store = PrototypeStore(preferences: preferences)
    XCTAssertTrue(store.visitMainChat(at: Date(timeIntervalSince1970: 1_000)))
    let after = preferences.persistentDomain(forName: suite) ?? [:]
    XCTAssertEqual(before as NSDictionary, after as NSDictionary)
  }

  func testClearingHistoryInvalidatesUnfinishedOffer() async throws {
    let store = PrototypeStore()
    let start = Date(timeIntervalSince1970: 1_000)
    let question = try XCTUnwrap(
      ChatQuestion(
        id: "when", prompt: "Khi nào?", mode: .single,
        options: [
          .init(id: "week", label: "Hằng tuần", note: "Mỗi tuần"),
          .init(id: "month", label: "Hằng tháng", note: "Mỗi tháng"),
        ]))
    XCTAssertTrue(store.visitMainChat(at: start))
    XCTAssertTrue(store.startQuestions([question], at: start))
    XCTAssertTrue(store.closeQuestions(at: start))
    XCTAssertTrue(store.visitMainChat(at: start.addingTimeInterval(1_800)))
    guard case .greeting(let greeting) = store.messages.last?.content,
      let id = greeting.continuationID
    else { return XCTFail("Expected an unfinished-work offer") }
    store.clearMainChatHistory()
    XCTAssertFalse(store.canContinueQuestions(id: id))
    XCTAssertFalse(store.continueQuestions(id: id, at: start.addingTimeInterval(1_801)))
  }
}
