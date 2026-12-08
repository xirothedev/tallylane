import Foundation
import Observation

// Session-only prototype state. It cannot schedule, persist, call a model or access the network.
@MainActor @Observable
public final class PrototypeStore {
  public private(set) var work: [PrototypeWorkItem] = []
  public private(set) var inbox: [PrototypeInboxItem] = []
  public private(set) var chatSession = UnifiedChatSession()
  public private(set) var messages: [PrototypeMessage] = []
  public private(set) var chatCompositionActive = false

  #if DEBUG
  public struct DraftTimelineEvent: Sendable {
    public let order: Int
    public let name: String
    public let context: String
    public let value: String
    public let valueLength: Int
  }
  public private(set) var draftTimeline: [DraftTimelineEvent] = []
  public var draftTimelineRecording = false
  public func recordDraftEvent(_ name: String, context: String, value: String) {
    guard draftTimelineRecording else { return }
    draftTimeline.append(.init(order: draftTimeline.count, name: name, context: context, value: value, valueLength: value.count))
  }
  #endif

  public func messages(for context: ChatContext) -> [PrototypeMessage] {
    messages
  }
  public func draft(for context: ChatContext) -> String {
    chatSession.draft
  }
  public func setDraft(_ value: String, for context: ChatContext) {
    chatSession.draft = value
    #if DEBUG
    recordDraftEvent("store.setDraft", context: String(describing: context), value: value)
    #endif
  }
  public private(set) var scenario: PrototypeScenario = .samples
  public var appearance: PrototypeAppearance = .system
  public private(set) var feedbackKey: String?
  public let showsDebugMenu: Bool
  #if DEBUG
  public let showsDraftTimelineDebug: Bool
  #endif

  public init(arguments: [String] = []) {
    showsDebugMenu =
      arguments.contains("-prototype-debug-menu")
      || arguments.contains("-prototype-scenario")
      || arguments.contains("-prototype-appearance")
    #if DEBUG
    showsDraftTimelineDebug = arguments.contains("-debug-draft-timeline")
    draftTimelineRecording = showsDraftTimelineDebug
    #endif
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
    chatSession = UnifiedChatSession()
    chatCompositionActive = false
    messages = []
    feedbackKey = nil
  }

  public func items(in section: WorkSection) -> [PrototypeWorkItem] {
    work.filter { $0.section == section }
  }

  // Suggestions remain in the fixture store until accepted, but belong in Inbox.
  public var visibleWork: [PrototypeWorkItem] {
    work.filter { $0.section != .suggested }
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

  @discardableResult
  public func proposeChatAttachment(_ context: ChatContext) -> UnifiedChatSession.AttachmentProposal {
    switch context {
    case .general: return .invalid
    case .work(let id): guard item(id) != nil else { return .invalid }
    case .inbox(let id): guard inboxItem(id) != nil else { return .invalid }
    }
    return chatSession.proposeAttachment(context)
  }

  public func resolveChatAttachmentReplacement(accept: Bool) {
    chatSession.resolveReplacement(accept: accept)
  }

  public func removeChatAttachment() { chatSession.removeAttachment() }

  public var chatAttachmentAvailable: Bool {
    guard let context = chatSession.attachment else { return true }
    switch context {
    case .general: return false
    case .work(let id): return item(id) != nil
    case .inbox(let id): return inboxItem(id) != nil
    }
  }

  public func setChatCompositionActive(_ active: Bool) { chatCompositionActive = active }

  public func notifyChatCompositionBlocksNavigation() {
    feedbackKey = "chat.composition.pendingContextSwitch"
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
    if let suggestionID = inboxItem(id)?.workID {
      work.removeAll { $0.id == suggestionID && $0.section == .suggested }
    }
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
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    guard trimmed.count <= 2_000 else {
      feedbackKey = "chat.tooLong"
      return false
    }
    guard scenario != .failure else {
      feedbackKey = "chat.failed"
      return false
    }
    guard chatAttachmentAvailable else {
      feedbackKey = "chat.attachment.unavailable"
      return false
    }
    // A sample prompt must not discard a different unfinished draft.
    let priorDraft = chatSession.draft
    chatSession.draft = text
    guard chatSession.send(), let turn = chatSession.turns.last else {
      chatSession.draft = priorDraft
      return false
    }
    if priorDraft != text { chatSession.draft = priorDraft }
    messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    messages.append(.init(content: .sampleReply, attachment: nil))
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

}
