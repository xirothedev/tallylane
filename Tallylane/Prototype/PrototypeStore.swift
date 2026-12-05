import Foundation
import Observation

// Session-only prototype state. It cannot schedule, persist, call a model or access the network.
@MainActor @Observable
public final class PrototypeStore {
  public private(set) var work: [PrototypeWorkItem] = []
  public private(set) var inbox: [PrototypeInboxItem] = []
  private var conversations: [ChatContext: [PrototypeMessage]] = [:]
  private var drafts: [ChatContext: String] = [:]
  public var messages: [PrototypeMessage] { messages(for: .general) }

  public func messages(for context: ChatContext) -> [PrototypeMessage] {
    conversations[context] ?? []
  }
  public func draft(for context: ChatContext) -> String { drafts[context] ?? "" }
  public func setDraft(_ value: String, for context: ChatContext) { drafts[context] = value }
  public private(set) var scenario: PrototypeScenario = .samples
  public var appearance: PrototypeAppearance = .system
  public private(set) var feedbackKey: String?
  public let showsDebugMenu: Bool

  public init(arguments: [String] = []) {
    showsDebugMenu =
      arguments.contains("-prototype-debug-menu")
      || arguments.contains("-prototype-scenario")
      || arguments.contains("-prototype-appearance")
    load(.samples)
    if let index = arguments.firstIndex(of: "-prototype-scenario"),
      arguments.indices.contains(index + 1),
      let scenario = PrototypeScenario(rawValue: arguments[index + 1])
    {
      load(scenario)
    }
    if let index = arguments.firstIndex(of: "-prototype-appearance"),
      arguments.indices.contains(index + 1),
      let appearance = PrototypeAppearance(rawValue: arguments[index + 1])
    {
      self.appearance = appearance
    }
  }

  public func load(_ scenario: PrototypeScenario) {
    self.scenario = scenario
    work = scenario == .samples ? PrototypeFixtures.work : []
    inbox = scenario == .samples ? PrototypeFixtures.inbox(now: Date()) : []
    conversations = [:]
    drafts = [:]
    feedbackKey = nil
  }

  public func items(in section: WorkSection) -> [PrototypeWorkItem] {
    work.filter { $0.section == section }
  }

  public func item(_ id: String) -> PrototypeWorkItem? { work.first { $0.id == id } }
  public func inboxItem(_ id: String) -> PrototypeInboxItem? { inbox.first { $0.id == id } }
  public func taskBadge(for inboxItem: PrototypeInboxItem) -> PrototypeTaskBadge? {
    let task = work.first {
      $0.section == .tasks && ($0.id == inboxItem.workID || $0.originInboxID == inboxItem.id)
    }
    guard let task else { return nil }
    return PrototypeTaskBadge(section: task.section, status: task.status)
  }
  public func source(_ id: String) -> PrototypeSource? {
    PrototypeFixtures.sources.first { $0.id == id }
  }

  public func approve(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations,
      [.draft, .awaitingApproval].contains(work[index].status)
    else { return }
    guard !work[index].sourceIDs.isEmpty,
      work[index].sourceIDs.allSatisfy({ source($0) != nil }),
      work[index].customSchedule != nil || work[index].scheduleKey != "draft.schedule.missing"
    else {
      feedbackKey = "draft.missing"
      return
    }
    work[index].status = .approvedDemo
    feedbackKey = "feedback.approved"
  }

  public func editDraft(_ id: String, title: String, schedule: String) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations
    else { return false }
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let schedule = schedule.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, !schedule.isEmpty else {
      feedbackKey = "draft.validation"
      return false
    }
    work[index].customTitle = String(title.prefix(160))
    work[index].customSchedule = String(schedule.prefix(300))
    work[index].status = .awaitingApproval
    feedbackKey = "feedback.edited"
    return true
  }

  public func acceptSuggestion(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .suggested
    else { return }
    work[index].section = .tasks
    work[index].status = .todo
    feedbackKey = "feedback.accepted"
  }

  public func dismissSuggestion(_ id: String) {
    work.removeAll { $0.id == id && $0.section == .suggested }
    feedbackKey = "feedback.dismissed"
  }

  public func toggleTask(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .tasks
    else { return }
    work[index].status = work[index].status == .completed ? .todo : .completed
    feedbackKey = "feedback.task"
  }

  public func togglePause(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      [.approvedDemo, .paused].contains(work[index].status)
    else { return }
    work[index].status = work[index].status == .paused ? .approvedDemo : .paused
    feedbackKey = "feedback.paused"
  }

  public func mockRun(_ id: String) {
    guard let item = item(id), item.status == .approvedDemo else {
      feedbackKey = "feedback.approvalRequired"
      return
    }
    guard !item.sourceIDs.isEmpty, item.sourceIDs.allSatisfy({ source($0) != nil }) else {
      feedbackKey = "draft.missing"
      return
    }
    let resultID = "mock-run-\(id)"
    if !inbox.contains(where: { $0.id == resultID }) {
      inbox.insert(
        .init(
          id: resultID, kind: .result, titleKey: "inbox.mockRun.title",
          bodyKey: "inbox.mockRun.body", sourceIDs: item.sourceIDs,
          workID: id, publishedAt: Date()), at: 0)
    }
    feedbackKey = "feedback.ran"
  }

  public func markRead(_ id: String) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isRead = true
  }

  public func rate(_ id: String, helpful: Bool) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isHelpful = helpful
    feedbackKey = "feedback.rated"
  }

  public func dismissInbox(_ id: String) {
    inbox.removeAll { $0.id == id }
    feedbackKey = "feedback.dismissed"
  }

  @discardableResult
  public func draftFromInbox(_ id: String) -> String? {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return nil }
    let workID = "draft-from-\(id)"
    if item(workID) == nil {
      work.append(
        .init(
          id: workID, section: .automations, titleKey: "fixture.chat.title",
          summaryKey: "fixture.chat.summary", status: .awaitingApproval,
          sourceIDs: inbox[index].sourceIDs, originInboxID: id))
    }
    inbox[index].workID = workID
    feedbackKey = "feedback.drafted"
    return workID
  }

  @discardableResult
  public func taskFromInbox(_ id: String) -> String? {
    guard let entry = inboxItem(id) else { return nil }
    let workID = "task-from-\(id)"
    if item(workID) == nil {
      work.append(
        .init(
          id: workID, section: .tasks, titleKey: entry.titleKey,
          summaryKey: "fixture.inboxTask.summary", status: .todo,
          sourceIDs: entry.sourceIDs, originInboxID: id))
    }
    feedbackKey = "feedback.accepted"
    return workID
  }

  public func send(_ text: String, context: ChatContext = .general) -> Bool {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return false }
    guard text.count <= 2_000 else {
      feedbackKey = "chat.tooLong"
      return false
    }
    guard scenario != .failure else {
      feedbackKey = "chat.failed"
      return false
    }
    conversations[context, default: []].append(.init(content: .user(text)))
    conversations[context, default: []].append(.init(content: .sampleReply))
    if context == .general && item("chat-draft") == nil {
      work.append(
        .init(
          id: "chat-draft", section: .automations, titleKey: "fixture.chat.title",
          summaryKey: "fixture.chat.summary", status: .draft,
          sourceIDs: PrototypeFixtures.rentSources))
    }
    feedbackKey = nil
    return true
  }

  public func newConversation(context: ChatContext = .general) {
    conversations[context] = []
    drafts[context] = ""
    feedbackKey = nil
  }
}
