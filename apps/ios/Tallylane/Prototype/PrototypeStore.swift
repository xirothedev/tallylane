import Foundation
import Observation

// Conversations and Automation fixtures are session-only. Personal work has its own local store.
@MainActor @Observable
public final class PrototypeStore {
  public enum MainTriggerKind {
    case importantAndUrgent, agentOnly, ordinary
  }

  public struct UrgentNotice {
    public let id: String
    public let inboxID: String
  }

  /// Minimal metadata kept after an Automation is deleted; never its conversation.
  public struct AutomationReference: Equatable, Sendable {
    public let id: String
    public let titleKey: String
    public let customTitle: String?
    public let deletedAt: Date
  }

  private struct AutomationChat {
    var session = UnifiedChatSession()
    var messages: [PrototypeMessage] = []
    var sections = ConversationSections()
    var questionFlow: AskQuestionFlow?
  }

  public internal(set) var work: [PrototypeWorkItem] = []
  public internal(set) var inbox: [PrototypeInboxItem] = []
  /// Actionable items first, then unread, then read; newest first in each group.
  public var orderedInbox: [PrototypeInboxItem] { InboxOrdering.ordered(inbox) }
  public private(set) var chatSession = UnifiedChatSession()
  public private(set) var messages: [PrototypeMessage] = []
  public private(set) var questionFlow: AskQuestionFlow?
  public private(set) var unfinishedQuestionFlow: AskQuestionFlow?
  public private(set) var chatCompositionActive = false
  private var automationChats: [String: AutomationChat] = [:]
  private var mainSections = ConversationSections()
  private var mainQueue = ConversationQueue()
  private var triggerInbox: [String: String] = [:]
  private var urgentNotices: [UrgentNotice] = []
  public private(set) var deletedAutomations: [String: AutomationReference] = [:]
  private static let greetingKey = "dev.xirothedev.tallylane.prototype.lastGreeting"
  private let preferences: UserDefaults?
  private let preferencesDomain: String?
  private var visits: ChatVisitPolicy
  @ObservationIgnored let personalPersistence: (any PersonalWorkPersistence)?
  var personalWork = PersonalWorkSnapshot()
  @ObservationIgnored var transientAttachments: [UUID: Data] = [:]
  @ObservationIgnored var personalWritePending = false
  public private(set) var personalWorkUnavailable = false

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
      draftTimeline.append(
        .init(
          order: draftTimeline.count, name: name, context: context, value: value,
          valueLength: value.count))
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
  public internal(set) var feedbackKey: String?
  public let showsDebugMenu: Bool
  #if DEBUG
    public let showsDraftTimelineDebug: Bool
  #endif

  public init(
    arguments: [String] = [], preferences: UserDefaults? = nil, preferencesDomain: String? = nil,
    personalPersistence: (any PersonalWorkPersistence)? = nil
  ) {
    self.personalPersistence = personalPersistence
    do {
      personalWork = try personalPersistence?.load() ?? PersonalWorkSnapshot()
    } catch {
      personalWorkUnavailable = true
    }
    self.preferences = preferences
    self.preferencesDomain = preferencesDomain
    let stored: Date?
    if let preferences, let preferencesDomain {
      stored = preferences.persistentDomain(forName: preferencesDomain)?[Self.greetingKey] as? Date
    } else {
      stored = nil
    }
    visits = ChatVisitPolicy(lastGreeting: stored)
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
    #if DEBUG
      if arguments.contains("-prototype-section-demo") {
        let start = Date(timeIntervalSince1970: 1_000)
        _ = send("Yêu cầu mẫu thứ nhất", at: start)
        _ = send("Yêu cầu mẫu tiếp theo", at: start.addingTimeInterval(1_800))
      }
      if arguments.contains("-prototype-urgent-demo") {
        _ = enqueueMainTrigger(
          id: "sample-rent-alert", group: "rent", kind: .importantAndUrgent,
          inboxID: "rent-proposal", requiresReview: true)
      }
      if arguments.contains("-prototype-unfinished-demo"),
        let question = ChatQuestion(
          id: "sample-frequency", prompt: "Bạn muốn xem thông tin khi nào?", mode: .single,
          options: [
            .init(id: "weekly", label: "Hằng tuần", note: "Mỗi tuần"),
            .init(id: "monthly", label: "Hằng tháng", note: "Mỗi tháng"),
          ])
      {
        let earlier = Date().addingTimeInterval(-1_801)
        _ = startQuestions([question], at: earlier)
        _ = selectQuestionOption("weekly", at: earlier)
        _ = closeQuestions(at: earlier)
      }
    #endif
  }

  public func load(_ scenario: PrototypeScenario) {
    self.scenario = scenario
    work = scenario == .samples ? PrototypeFixtures.work : []
    work.removeAll { fixture in
      personalWork.removedFixtureTaskIDs.contains(fixture.id)
        || personalWork.tasks.contains { $0.id == fixture.id }
    }
    work.insert(contentsOf: personalWork.tasks, at: 0)
    inbox = scenario == .samples ? PrototypeFixtures.inbox(now: Date()) : []
    for index in inbox.indices {
      if let task = personalWork.tasks.first(where: { $0.originInboxID == inbox[index].id }) {
        inbox[index].workID = task.id
      } else if let workID = inbox[index].workID,
        personalWork.removedFixtureTaskIDs.contains(workID)
      {
        inbox[index].workID = nil
      }
    }
    chatSession = UnifiedChatSession()
    chatCompositionActive = false
    messages = []
    automationChats = [:]
    mainSections = ConversationSections()
    mainQueue = ConversationQueue()
    triggerInbox = [:]
    urgentNotices = []
    questionFlow = nil
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
    deletedAutomations = [:]
    feedbackKey = nil
  }

  public var queuedMainTriggers: [ConversationQueue.Item] { mainQueue.queuedItems }
  public var nextMainTrigger: ConversationQueue.Item? { mainQueue.nextReady() }
  public var urgentNotice: UrgentNotice? {
    urgentNotices.first { inboxItem($0.inboxID) != nil }
  }

  public func inboxForMainTrigger(id: String) -> PrototypeInboxItem? {
    guard let inboxID = triggerInbox[id] else { return nil }
    return inboxItem(inboxID)
  }

  public func mainTriggerHasInbox(id: String) -> Bool { triggerInbox[id] != nil }

  @discardableResult
  public func beginMainWork(group: String) -> Bool { mainQueue.beginWork(group: group) }

  @discardableResult
  public func finishMainWork(group: String) -> Bool { mainQueue.finishWork(group: group) }

  @discardableResult
  public func enqueueMainTrigger(
    id: String, group: String, kind: MainTriggerKind, inboxID: String?, requiresReview: Bool
  ) -> Bool {
    guard kind != .ordinary else { return false }
    if kind == .importantAndUrgent || requiresReview {
      guard inboxID != nil else { return false }
    }
    if let inboxID, inboxItem(inboxID) == nil { return false }
    guard mainQueue.enqueue(id: id, group: group) else { return false }
    if let inboxID { triggerInbox[id] = inboxID }
    if kind == .importantAndUrgent, let inboxID {
      urgentNotices.append(UrgentNotice(id: id, inboxID: inboxID))
    }
    return true
  }

  public func acknowledgeUrgentNotice(id: String) {
    urgentNotices.removeAll { $0.id == id }
  }

  public func resolveMainTrigger(id: String) {
    mainQueue.resolve(id: id)
    triggerInbox[id] = nil
    urgentNotices.removeAll { $0.id == id }
  }

  public func automationMessages(id: String) -> [PrototypeMessage] {
    guard item(id)?.section == .automations else { return [] }
    return automationChats[id]?.messages ?? []
  }

  public func automationDraft(id: String) -> String {
    guard item(id)?.section == .automations else { return "" }
    return automationChats[id]?.session.draft ?? ""
  }

  public func automationSession(id: String) -> UnifiedChatSession? {
    guard item(id)?.section == .automations else { return nil }
    return automationChats[id]?.session ?? UnifiedChatSession()
  }

  @discardableResult
  public func proposeAutomationAttachment(
    _ context: ChatContext, id: String
  ) -> UnifiedChatSession.AttachmentProposal {
    guard item(id)?.section == .automations, chatContextAvailable(context) else { return .invalid }
    var chat = automationChats[id] ?? AutomationChat()
    let result = chat.session.proposeAttachment(context)
    automationChats[id] = chat
    return result
  }

  public func resolveAutomationAttachment(accept: Bool, id: String) {
    guard item(id)?.section == .automations, var chat = automationChats[id] else { return }
    chat.session.resolveReplacement(accept: accept)
    automationChats[id] = chat
  }

  public func removeAutomationAttachment(id: String) {
    guard item(id)?.section == .automations, var chat = automationChats[id] else { return }
    chat.session.removeAttachment()
    automationChats[id] = chat
  }

  /// Deletes the Automation and its conversation, retaining only reference metadata.
  @discardableResult
  public func deleteAutomation(id: String, at time: Date = Date()) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations
    else { return false }
    let item = work[index]
    deletedAutomations[id] = AutomationReference(
      id: id, titleKey: item.titleKey, customTitle: item.customTitle, deletedAt: time)
    work.remove(at: index)
    automationChats[id] = nil
    return true
  }

  public func automationReference(id: String) -> AutomationReference? {
    deletedAutomations[id]
  }

  public func automationAttachmentAvailable(id: String) -> Bool {
    guard let session = automationSession(id: id) else { return false }
    guard let attachment = session.attachment else { return true }
    return chatContextAvailable(attachment)
  }

  public func setAutomationDraft(_ value: String, id: String) {
    guard item(id)?.section == .automations else { return }
    var chat = automationChats[id] ?? AutomationChat()
    chat.session.draft = value
    automationChats[id] = chat
  }

  public func react(_ helpful: Bool, to messageID: UUID, automationID: String?) {
    if let automationID {
      guard var chat = automationChats[automationID],
        chat.messages.contains(where: { $0.id == messageID })
      else { return }
      chat.session.toggleReaction(helpful, to: messageID)
      automationChats[automationID] = chat
    } else if messages.contains(where: { $0.id == messageID }) {
      chatSession.toggleReaction(helpful, to: messageID)
    }
  }

  @discardableResult
  public func sendAutomation(_ text: String, id: String, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive, item(id)?.section == .automations else { return false }
    guard scenario != .failure else {
      feedbackKey = "chat.failed"
      return false
    }
    guard automationAttachmentAvailable(id: id) else {
      feedbackKey = "chat.attachment.unavailable"
      return false
    }
    guard text.trimmingCharacters(in: .whitespacesAndNewlines).count <= 2_000 else {
      feedbackKey = "chat.tooLong"
      return false
    }
    var chat = automationChats[id] ?? AutomationChat()
    let priorDraft = chat.session.draft
    chat.session.draft = text
    guard chat.session.send(), let turn = chat.session.turns.last else { return false }
    if priorDraft != text { chat.session.draft = priorDraft }
    if let recap = chat.sections.recordExchange(turn.text, at: time) {
      chat.messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    chat.messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    chat.messages.append(.init(content: .automationReply, attachment: nil))
    automationChats[id] = chat
    feedbackKey = nil
    return true
  }

  public func clearMainChatHistory() {
    messages.removeAll()
    chatSession.clearHistory()
    mainSections = ConversationSections()
    questionFlow = nil
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
  }

  #if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
    @discardableResult
    public func runCodeModeSample(at time: Date = Date()) -> Bool {
      guard !chatCompositionActive, scenario != .failure else { return false }
      let source = """
        const records = JSON.parse(tool("list", "{}")).records;
        const value = JSON.parse(tool("sum", JSON.stringify({ids: records.map(r => r.id)}))).total;
        tool("show_total", "{}");
        value;
        """
      guard
        case .accepted(_, _, let components, _) = SyntheticCodeRuntime.run(
          source, grants: [.list, .sum, .showTotal]), components.count == 1,
        let component = components.first
      else { return false }
      if let recap = mainSections.beginAgentActivity(at: time) {
        messages.append(.init(content: .sectionRecap(recap), attachment: nil))
      }
      messages.append(.init(content: .codeSampleTotal(component), attachment: nil))
      return true
    }
  #endif

  @discardableResult
  public func visitMainChat(at time: Date = Date(), calendar: Calendar = .current) -> Bool {
    guard !chatCompositionActive else { return false }
    if let preferences, let preferencesDomain,
      let stored = preferences.persistentDomain(forName: preferencesDomain)?[Self.greetingKey]
        as? Date
    {
      visits.restoreLastGreeting(stored)
    }
    guard let greeting = visits.visit(at: time, calendar: calendar) else { return false }
    if greeting.kind == .day || greeting.kind == .dayAndUnfinished,
      let preferences, let preferencesDomain, !preferencesDomain.isEmpty
    {
      preferences.set(time, forKey: Self.greetingKey)
    }
    if let recap = mainSections.beginAgentActivity(at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .greeting(greeting), attachment: nil))
    return true
  }

  public func canContinueQuestions(id: UUID) -> Bool {
    questionFlow == nil && unfinishedQuestionFlow != nil && visits.canContinue(id: id)
  }

  @discardableResult
  public func continueQuestions(id: UUID, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive, canContinueQuestions(id: id),
      let flow = unfinishedQuestionFlow?.makeContinuation(), visits.consumeContinuation(id: id)
    else { return false }
    if let recap = mainSections.beginAgentActivity(at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    questionFlow = flow
    unfinishedQuestionFlow = nil
    return true
  }

  public func questions(forAutomation id: String?) -> AskQuestionFlow? {
    guard let id else { return questionFlow }
    guard item(id)?.section == .automations else { return nil }
    return automationChats[id]?.questionFlow
  }

  @discardableResult
  public func startQuestions(
    _ questions: [ChatQuestion], automationID: String? = nil, at time: Date = Date()
  ) -> Bool {
    guard !chatCompositionActive, let flow = AskQuestionFlow(questions: questions) else {
      return false
    }
    if let id = automationID {
      guard item(id)?.section == .automations else { return false }
      var chat = automationChats[id] ?? AutomationChat()
      guard chat.questionFlow == nil else { return false }
      if let recap = chat.sections.beginAgentActivity(at: time) {
        chat.messages.append(.init(content: .sectionRecap(recap), attachment: nil))
      }
      chat.questionFlow = flow
      automationChats[id] = chat
      return true
    }
    guard questionFlow == nil else { return false }
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
    if let recap = mainSections.beginAgentActivity(at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    questionFlow = flow
    return true
  }

  @discardableResult
  public func selectQuestionOption(
    _ id: String, automationID: String? = nil, at time: Date = Date()
  ) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return false }
      let selected = chat.questionFlow?.select(optionID: id) ?? false
      if selected { chat.sections.recordActivity(at: time) }
      automationChats[automationID] = chat
      return selected
    }
    let selected = questionFlow?.select(optionID: id) ?? false
    if selected { mainSections.recordActivity(at: time) }
    return selected
  }

  public func setQuestionCustomAnswer(
    _ text: String, automationID: String? = nil, at time: Date = Date()
  ) {
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return }
      guard chat.questionFlow != nil else { return }
      chat.questionFlow?.setCustomAnswer(text)
      chat.sections.recordActivity(at: time)
      automationChats[automationID] = chat
      return
    }
    guard questionFlow != nil else { return }
    questionFlow?.setCustomAnswer(text)
    mainSections.recordActivity(at: time)
  }

  @discardableResult
  public func nextQuestion(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return false }
      let moved = chat.questionFlow?.next() ?? false
      if moved { chat.sections.recordActivity(at: time) }
      automationChats[automationID] = chat
      return moved
    }
    let moved = questionFlow?.next() ?? false
    if moved { mainSections.recordActivity(at: time) }
    return moved
  }

  @discardableResult
  public func previousQuestion(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID]
      else { return false }
      let moved = chat.questionFlow?.previous() ?? false
      if moved { chat.sections.recordActivity(at: time) }
      automationChats[automationID] = chat
      return moved
    }
    let moved = questionFlow?.previous() ?? false
    if moved { mainSections.recordActivity(at: time) }
    return moved
  }

  @discardableResult
  public func closeQuestions(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID],
        var flow = chat.questionFlow
      else { return false }
      flow.close()
      chat.sections.recordActivity(at: time)
      chat.questionFlow = nil
      automationChats[automationID] = chat
      return true
    }
    guard var flow = questionFlow else { return false }
    flow.close()
    mainSections.recordActivity(at: time)
    visits.markUnfinished(at: time)
    unfinishedQuestionFlow = flow
    questionFlow = nil
    return true
  }

  @discardableResult
  public func submitQuestions(automationID: String? = nil, at time: Date = Date()) -> Bool {
    guard !chatCompositionActive else { return false }
    if let automationID {
      guard item(automationID)?.section == .automations, var chat = automationChats[automationID],
        let answers = chat.questionFlow?.submit()
      else { return false }
      if let recap = chat.sections.recordExchange(questionSummary(answers), at: time) {
        chat.messages.append(.init(content: .sectionRecap(recap), attachment: nil))
      }
      chat.messages.append(.init(content: .questionAnswers(answers), attachment: nil))
      chat.messages.append(.init(content: .automationReply, attachment: nil))
      chat.questionFlow = nil
      automationChats[automationID] = chat
      return true
    }
    guard let answers = questionFlow?.submit() else { return false }
    if let recap = mainSections.recordExchange(questionSummary(answers), at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .questionAnswers(answers), attachment: nil))
    messages.append(.init(content: .sampleReply, attachment: nil))
    questionFlow = nil
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
    return true
  }

  private func questionSummary(_ answers: [AskQuestionFlow.Answer]) -> String {
    answers.map { "\($0.question): \($0.answers.joined(separator: ", "))" }
      .joined(separator: "\n")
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
  public var sources: [PrototypeSource] {
    scenario == .empty ? [] : PrototypeFixtures.sources
  }

  public func source(_ id: String) -> PrototypeSource? {
    sources.first { $0.id == id }
  }

  @discardableResult
  public func proposeChatAttachment(_ context: ChatContext) -> UnifiedChatSession.AttachmentProposal
  {
    guard chatContextAvailable(context) else { return .invalid }
    return chatSession.proposeAttachment(context)
  }

  private func chatContextAvailable(_ context: ChatContext) -> Bool {
    switch context {
    case .general: return false
    case .work(let id): return item(id) != nil
    case .inbox(let id): return inboxItem(id) != nil
    }
  }

  public func resolveChatAttachmentReplacement(accept: Bool) {
    chatSession.resolveReplacement(accept: accept)
  }

  public func removeChatAttachment() { chatSession.removeAttachment() }

  public var chatAttachmentAvailable: Bool {
    guard let context = chatSession.attachment else { return true }
    return chatContextAvailable(context)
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
    guard canReviewAutomation(work[index]) else {
      feedbackKey = "draft.missing"
      return
    }
    work[index].status = .approvedDemo
    feedbackKey = nil
  }

  private func canReviewAutomation(_ item: PrototypeWorkItem) -> Bool {
    guard !item.sourceIDs.isEmpty, item.sourceIDs.allSatisfy({ source($0) != nil }) else {
      return false
    }
    guard let configuration = item.automation else {
      return item.customSchedule != nil || item.scheduleKey != "draft.schedule.missing"
    }
    guard !configuration.actions.isEmpty,
      !configuration.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return false }
    do {
      if let schedule = try configuration.schedule() {
        _ = try schedule.nextOccurrence(after: Date())
      }
      return true
    } catch {
      return false
    }
  }

  @discardableResult
  public func editAutomation(
    _ id: String, title: String, configuration: AutomationConfiguration, sourceIDs: [String]
  ) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .automations })
    else { return false }
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    var configuration = configuration
    configuration.instructions = configuration.instructions.trimmingCharacters(
      in: .whitespacesAndNewlines)
    guard (1...160).contains(title.count),
      (1...2_000).contains(configuration.instructions.count),
      Set(sourceIDs).count == sourceIDs.count, sourceIDs.allSatisfy({ source($0) != nil })
    else { return false }
    if configuration.timing == .existing, work[index].scheduleKey == "draft.schedule.missing",
      work[index].customSchedule == nil
    {
      return false
    }
    do { _ = try configuration.schedule() } catch { return false }
    work[index].customTitle = title
    if configuration.timing != .existing { work[index].customSchedule = nil }
    work[index].automation = configuration
    work[index].sourceIDs = sourceIDs
    work[index].status = .awaitingApproval
    feedbackKey = nil
    return true
  }

  public func submitAutomationMessage(_ input: String) {
    messages.append(.init(content: .user(input), attachment: nil))
  }

  public func recordAutomationIntakeQuestion(_ question: String) {
    messages.append(.init(content: .automationIntakeQuestion(question), attachment: nil))
  }

  /// A text-only proposal from Agent leaves the reviewed schedule and scope on the same draft.
  @discardableResult
  public func reviseAutomationText(
    _ id: String, previousTitle: String, previousInstructions: String,
    title: String, instructions: String
  ) -> Bool {
    guard let item = item(id), [.draft, .awaitingApproval].contains(item.status),
      item.customTitle == previousTitle, var configuration = item.automation,
      configuration.instructions == previousInstructions
    else { return false }
    configuration.instructions = instructions
    guard editAutomation(id, title: title, configuration: configuration, sourceIDs: item.sourceIDs)
    else { return false }
    messages.append(.init(content: .automationDraft(id), attachment: nil))
    return true
  }

  @discardableResult
  public func proposeAutomation(_ input: String, title: String, instructions: String) -> String? {
    appendAutomationDraft(title: title, instructions: instructions, submittedInput: input)
  }

  @discardableResult
  public func appendAutomationDraft(
    title: String, instructions: String, submittedInput: String? = nil
  ) -> String? {
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let instructions = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...160).contains(title.count), (1...2_000).contains(instructions.count) else {
      return nil
    }
    let id = UUID().uuidString
    work.insert(
      .init(
        id: id, section: .automations, titleKey: "", summaryKey: "",
        status: .draft, customTitle: title, automation: .init(instructions: instructions)), at: 0)
    if let submittedInput { submitAutomationMessage(submittedInput) }
    messages.append(.init(content: .automationDraft(id), attachment: nil))
    return id
  }

  public func editDraft(_ id: String, title: String, schedule: String) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations
    else { return false }
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let schedule = schedule.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, !schedule.isEmpty else { return false }
    work[index].customTitle = String(title.prefix(160))
    work[index].customSchedule = String(schedule.prefix(300))
    work[index].status = .awaitingApproval
    feedbackKey = nil
    return true
  }

  public func acceptSuggestion(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .suggested })
    else { return }
    var task = work[index]
    task.section = .tasks
    task.status = .todo
    guard savePersonalTask(task) else { return }
    work[index] = task
    feedbackKey = nil
  }

  public func dismissSuggestion(_ id: String) {
    work.removeAll { $0.id == id && $0.section == .suggested }
    feedbackKey = nil
  }

  @discardableResult
  public func createTask(_ fields: TaskFields) -> String? {
    let candidate = PrototypeWorkItem(
      id: UUID().uuidString, section: .tasks, titleKey: "", summaryKey: "", status: fields.status,
      customTitle: fields.title, customSummary: fields.note, dueDate: fields.dueDate,
      savedTaskProperties: fields.properties)
    guard let task = validatedTask(candidate) else {
      personalWorkFailure()
      return nil
    }
    guard savePersonalTask(task) else { return nil }
    work.insert(task, at: 0)
    feedbackKey = nil
    return task.id
  }

  @discardableResult
  public func editTask(
    _ original: PrototypeWorkItem, fields: TaskFields
  ) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == original.id && $0.section == .tasks }),
      work[index] == original
    else { return personalWorkFailure("personal.error.changed") }
    var candidate = work[index]
    candidate.customTitle = fields.title
    candidate.customSummary = fields.note
    candidate.dueDate = fields.dueDate
    candidate.status = fields.status
    candidate.savedTaskProperties = fields.properties
    guard let task = validatedTask(candidate) else { return personalWorkFailure() }
    guard savePersonalTask(task) else { return false }
    work[index] = task
    feedbackKey = nil
    return true
  }

  @discardableResult
  public func deleteTask(_ id: String) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .tasks }) else {
      return personalWorkFailure("personal.error.changed")
    }
    var next = personalWork
    next.tasks.removeAll { $0.id == id }
    if PrototypeFixtures.work.contains(where: { $0.id == id }) {
      next.removedFixtureTaskIDs.insert(id)
    }
    guard updatePersonalWork(next) else { return false }
    work.remove(at: index)
    for entry in inbox.indices where inbox[entry].workID == id {
      inbox[entry].workID = nil
    }
    return true
  }

  @discardableResult
  public func toggleTask(_ id: String) -> PrototypeStatus? {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .tasks }) else {
      feedbackKey = "personal.error.changed"
      return nil
    }
    var task = work[index]
    task.status = task.status == .completed ? .todo : .completed
    guard savePersonalTask(task) else { return nil }
    work[index] = task
    feedbackKey = nil
    return task.status
  }

  public func togglePause(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      [.approvedDemo, .paused].contains(work[index].status)
    else { return }
    if work[index].status == .paused, !canReviewAutomation(work[index]) {
      feedbackKey = "draft.missing"
      return
    }
    work[index].status = work[index].status == .paused ? .approvedDemo : .paused
    feedbackKey = nil
  }

  @discardableResult
  public func mockRun(_ id: String) -> Bool {
    guard let item = item(id), item.status == .approvedDemo else {
      if feedbackKey != "draft.missing" { feedbackKey = "feedback.approvalRequired" }
      return false
    }
    guard !item.sourceIDs.isEmpty, item.sourceIDs.allSatisfy({ source($0) != nil }) else {
      feedbackKey = "draft.missing"
      return false
    }
    let resultID = "mock-run-\(id)"
    if item.automation?.actions.contains(.showInAgent) == true {
      var chat = automationChats[id] ?? AutomationChat()
      chat.messages.append(.init(content: .automationReply, attachment: nil))
      automationChats[id] = chat
    }
    if item.automation?.actions.contains(.notifyInbox) ?? true,
      !inbox.contains(where: { $0.id == resultID })
    {
      inbox.insert(
        .init(
          id: resultID, kind: .result, titleKey: "inbox.mockRun.title",
          bodyKey: "inbox.mockRun.body", sourceIDs: item.sourceIDs,
          workID: id, publishedAt: Date()), at: 0)
    }
    feedbackKey = nil
    return true
  }

  public func markRead(_ id: String) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isRead = true
  }

  public func markUnread(_ id: String) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isRead = false
  }

  /// Records what was decided for an item. Read state stays separate and the item is kept.
  @discardableResult
  public func setInboxOutcome(_ outcome: InboxOutcome, id: String) -> Bool {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return false }
    inbox[index].outcome = outcome
    return true
  }

  /// Updates a finding in place. Identity, read state and outcome stay with the item.
  @discardableResult
  public func refreshInbox(
    _ id: String, titleKey: String? = nil, bodyKey: String? = nil, sourceIDs: [String]? = nil,
    at time: Date = Date()
  ) -> Bool {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return false }
    if let titleKey { inbox[index].titleKey = titleKey }
    if let bodyKey { inbox[index].bodyKey = bodyKey }
    if let sourceIDs { inbox[index].sourceIDs = sourceIDs }
    inbox[index].publishedAt = time
    return true
  }

  public func rate(_ id: String, helpful: Bool) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isHelpful = helpful
    feedbackKey = nil
  }

  public func dismissInbox(_ id: String) {
    if let suggestionID = inboxItem(id)?.workID {
      work.removeAll { $0.id == suggestionID && $0.section == .suggested }
    }
    // Processing the linked item resolves its trigger; merely reading it does not.
    for triggerID in triggerInbox.filter({ $0.value == id }).map(\.key) {
      resolveMainTrigger(id: triggerID)
    }
    inbox.removeAll { $0.id == id }
    feedbackKey = nil
  }

  @discardableResult
  public func draftFromInbox(_ id: String) -> String? {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return nil }
    let initialID = "draft-from-\(id)"
    let existing = work.first { $0.section == .automations && $0.originInboxID == id }
    let workID =
      existing?.id ?? (deletedAutomations[initialID] == nil ? initialID : UUID().uuidString)
    if item(workID) == nil {
      work.append(
        .init(
          id: workID, section: .automations, titleKey: "fixture.chat.title",
          summaryKey: "fixture.chat.summary", status: .awaitingApproval,
          sourceIDs: inbox[index].sourceIDs, originInboxID: id))
    }
    inbox[index].workID = workID
    inbox[index].outcome = .accepted
    feedbackKey = nil
    return workID
  }

  @discardableResult
  public func taskFromInbox(_ id: String) -> String? {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return nil }
    let existing = work.first { $0.section == .tasks && $0.originInboxID == id }
    let workID = existing?.id ?? UUID().uuidString
    if existing == nil {
      let task = PrototypeWorkItem(
        id: workID, section: .tasks, titleKey: inbox[index].titleKey,
        summaryKey: "fixture.inboxTask.summary", status: .todo,
        sourceIDs: inbox[index].sourceIDs, originInboxID: id)
      guard savePersonalTask(task) else { return nil }
      work.append(task)
    }
    inbox[index].workID = workID
    feedbackKey = nil
    return workID
  }

  public func send(_ text: String, at time: Date = Date()) -> Bool {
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
    if let recap = mainSections.recordExchange(turn.text, at: time) {
      messages.append(.init(content: .sectionRecap(recap), attachment: nil))
    }
    messages.append(.init(content: .user(turn.text), attachment: turn.attachment))
    messages.append(.init(content: .sampleReply, attachment: nil))
    if item("chat-draft") == nil, deletedAutomations["chat-draft"] == nil {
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
