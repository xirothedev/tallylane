import Foundation
import Observation

extension PrototypeStore {
  /// Approve.
  public func approve(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations,
      [.draft, .awaitingApproval].contains(work[index].status)
    else { return }
    guard canReviewAutomation(work[index]) else {
      feedbackKey = "draft.missing"
      return
    }
    var approved = work[index]
    approved.status = .approvedDemo
    guard
      saveAutomation(approved, onStored: { self.resolveInbox(forWork: id, as: .accepted) })
    else { return }
    work[index] = approved
    feedbackKey = nil
  }

  /// An Automation needs something to read: a valid data scope, or sample sources that still exist.
  private func hasDataToRead(_ item: PrototypeWorkItem) -> Bool {
    if let scope = item.automation?.dataScope { return scope.isValid }
    return !item.sourceIDs.isEmpty && item.sourceIDs.allSatisfy { source($0) != nil }
  }

  func canReviewAutomation(_ item: PrototypeWorkItem) -> Bool {
    guard hasDataToRead(item) else { return false }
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

  /// Edit Automation.
  @discardableResult
  public func editAutomation(
    _ id: String, title: String, configuration: AutomationConfiguration, sourceIDs: [String]
  ) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .automations })
    else { return false }
    // A later reader must not mistake an earlier storage failure for this attempt's.
    feedbackKey = nil
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    var configuration = configuration
    configuration.instructions = configuration.instructions.trimmingCharacters(
      in: .whitespacesAndNewlines)
    guard (1...160).contains(title.count),
      (1...2_000).contains(configuration.instructions.count),
      Set(sourceIDs).count == sourceIDs.count, sourceIDs.allSatisfy({ source($0) != nil }),
      configuration.dataScope?.isValid != false
    else { return false }
    if configuration.timing == .existing, work[index].scheduleKey == "draft.schedule.missing",
      work[index].customSchedule == nil
    {
      return false
    }
    do { _ = try configuration.schedule() } catch { return false }
    var edited = work[index]
    edited.customTitle = title
    if configuration.timing != .existing { edited.customSchedule = nil }
    edited.automation = configuration
    edited.sourceIDs = sourceIDs
    edited.status = .awaitingApproval
    guard saveAutomation(edited) else { return false }
    work[index] = edited
    feedbackKey = nil
    return true
  }

  /// Submit Automation Message.
  public func submitAutomationMessage(_ input: String) {
    messages.append(.init(content: .user(input), attachment: nil))
  }

  /// Record Automation Intake Question.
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

  /// Propose Automation.
  @discardableResult
  public func proposeAutomation(_ input: String, title: String, instructions: String) -> String? {
    appendAutomationDraft(title: title, instructions: instructions, submittedInput: input)
  }

  /// Append Automation Draft.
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
    let draft = PrototypeWorkItem(
      id: id, section: .automations, titleKey: "", summaryKey: "",
      status: .draft, customTitle: title, automation: .init(instructions: instructions))
    // The request stays in the chat if the draft is refused, so its text is not lost.
    let discardCard: @MainActor () -> Void = {
      self.messages.removeAll {
        if case .automationDraft(let draftID) = $0.content { draftID == id } else { false }
      }
    }
    guard saveAutomation(draft, onRefused: discardCard) else { return nil }
    work.insert(draft, at: 0)
    if let submittedInput { submitAutomationMessage(submittedInput) }
    messages.append(.init(content: .automationDraft(id), attachment: nil))
    return id
  }

  /// Edit Draft.
  public func editDraft(_ id: String, title: String, schedule: String) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id }),
      work[index].section == .automations
    else { return false }
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let schedule = schedule.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, !schedule.isEmpty else { return false }
    var edited = work[index]
    edited.customTitle = String(title.prefix(160))
    edited.customSchedule = String(schedule.prefix(300))
    edited.status = .awaitingApproval
    guard saveAutomation(edited) else { return false }
    work[index] = edited
    feedbackKey = nil
    return true
  }
  /// Toggle Pause.
  public func togglePause(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id }),
      [.approvedDemo, .paused].contains(work[index].status)
    else { return }
    if work[index].status == .paused, !canReviewAutomation(work[index]) {
      feedbackKey = "draft.missing"
      return
    }
    var toggled = work[index]
    toggled.status = toggled.status == .paused ? .approvedDemo : .paused
    guard saveAutomation(toggled) else { return }
    work[index] = toggled
    feedbackKey = nil
  }

  /// Mock Run.
  @discardableResult
  public func mockRun(_ id: String) -> Bool {
    guard let item = item(id), item.status == .approvedDemo else {
      if feedbackKey != "draft.missing" { feedbackKey = "feedback.approvalRequired" }
      return false
    }
    guard hasDataToRead(item) else {
      feedbackKey = "draft.missing"
      return false
    }
    let resultID = "mock-run-\(id)"
    let hasFinding = item.automation?.actions.contains(.notifyInbox) ?? true
    if item.automation?.actions.contains(.showInAgent) == true {
      var chat = automationChats[id] ?? AutomationChat()
      chat.messages.append(.init(content: .automationReply, attachment: nil))
      automationChats[id] = chat
    }
    if hasFinding, !inbox.contains(where: { $0.id == resultID }) {
      inbox.insert(
        .init(
          id: resultID, kind: .result, titleKey: "inbox.mockRun.title",
          bodyKey: "inbox.mockRun.body", sourceIDs: item.sourceIDs,
          workID: id, publishedAt: Date()), at: 0)
    }
    createAutomationRunThread(for: item, hasFinding: hasFinding)
    feedbackKey = nil
    return true
  }

  /// Every Automation run creates one Agent thread bound to the Automation Work item.
  ///
  /// Quiet runs keep the thread in run history and do not create Inbox or chat messages.
  func createAutomationRunThread(for item: PrototypeWorkItem, hasFinding: Bool) {
    let title = item.customTitle ?? item.id
    guard
      let thread = createAgentThread(
        parent: .automation(item.id), prompt: "Automation run: \(title)", title: title)
    else { return }
    _ = bindAgentThread(thread.id, to: .work(item.id))
    let summary =
      hasFinding
      ? "Automation run completed with a finding."
      : "Automation run completed with nothing to report."
    _ = AgentThreadRunner.finishThread(id: thread.id, store: self, summary: summary)
  }
}
