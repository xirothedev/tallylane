import Foundation
import Observation

extension PrototypeStore {
  /// Items.
  public func items(in section: WorkSection) -> [PrototypeWorkItem] {
    work.filter { $0.section == section }
  }

  /// Work items shown outside Inbox.
  ///
  /// Suggestions remain in the fixture store until accepted, but belong in Inbox.
  public var visibleWork: [PrototypeWorkItem] {
    work.filter { $0.section != .suggested }
  }

  /// Item.
  public func item(_ id: String) -> PrototypeWorkItem? { work.first { $0.id == id } }
  /// Inbox Item.
  public func inboxItem(_ id: String) -> PrototypeInboxItem? { inbox.first { $0.id == id } }
  /// Task Badge.
  public func taskBadge(for inboxItem: PrototypeInboxItem) -> PrototypeTaskBadge? {
    let task = work.first {
      $0.section == .tasks && ($0.id == inboxItem.workID || $0.originInboxID == inboxItem.id)
    }
    guard let task else { return nil }
    return PrototypeTaskBadge(section: task.section, status: task.status)
  }
  /// Items still waiting for a decision, in Inbox order.
  ///
  /// Tasks live in Work, and results stay in their Automation's history.
  public var pendingInbox: [PrototypeInboxItem] {
    orderedInbox.filter {
      $0.outcome == .pending && [.draft, .review, .finding].contains($0.kind)
    }
  }

  /// Items set aside, which can still be restored.
  public var dismissedInbox: [PrototypeInboxItem] {
    orderedInbox.filter { $0.outcome == .dismissed }
  }

  /// Results of one Automation, newest first.
  public func results(forAutomation id: String) -> [PrototypeInboxItem] {
    inbox.filter { $0.kind == .result && $0.workID == id }
      .sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
  }

  /// Records a decision on every pending item that points at one work item.
  func resolveInbox(forWork id: String, as outcome: InboxOutcome) {
    for index in inbox.indices
    where inbox[index].workID == id && inbox[index].outcome == .pending
      && inbox[index].kind != .result
    {
      inbox[index].outcome = outcome
    }
  }

  /// Sources.
  public var sources: [PrototypeSource] {
    scenario == .empty ? [] : PrototypeFixtures.sources
  }

  /// Source.
  public func source(_ id: String) -> PrototypeSource? {
    sources.first { $0.id == id }
  }
  /// Accept Suggestion.
  public func acceptSuggestion(_ id: String) {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .suggested })
    else { return }
    var task = work[index]
    task.section = .tasks
    task.status = .todo
    guard savePersonalTask(task) else { return }
    work[index] = task
    resolveInbox(forWork: id, as: .accepted)
    feedbackKey = nil
  }

  /// Dismiss Suggestion.
  public func dismissSuggestion(_ id: String) {
    let count = work.count
    work.removeAll { $0.id == id && $0.section == .suggested }
    if work.count != count { resolveInbox(forWork: id, as: .dismissed) }
    feedbackKey = nil
  }

  /// Create Task.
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

  /// Edit Task.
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

  /// Delete Task.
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

  /// Toggle Task.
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
  /// Mark Read.
  public func markRead(_ id: String) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isRead = true
  }

  /// Mark Unread.
  public func markUnread(_ id: String) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isRead = false
  }

  /// Records what was decided for an item.
  ///
  /// Read state stays separate and the item is kept.
  @discardableResult
  public func setInboxOutcome(_ outcome: InboxOutcome, id: String) -> Bool {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return false }
    inbox[index].outcome = outcome
    return true
  }

  /// Updates a finding in place.
  ///
  /// Identity, read state and outcome stay with the item.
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

  /// Rate.
  public func rate(_ id: String, helpful: Bool) {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
    inbox[index].isHelpful = helpful
    feedbackKey = nil
  }

  /// Dismiss Inbox.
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

  /// Draft From Inbox.
  @discardableResult
  public func draftFromInbox(_ id: String) -> String? {
    guard let index = inbox.firstIndex(where: { $0.id == id }) else { return nil }
    let initialID = "draft-from-\(id)"
    let existing = work.first { $0.section == .automations && $0.originInboxID == id }
    let workID =
      existing?.id ?? (deletedAutomations[initialID] == nil ? initialID : UUID().uuidString)
    if item(workID) == nil {
      let proposal = PrototypeWorkItem(
        id: workID, section: .automations, titleKey: "fixture.chat.title",
        summaryKey: "fixture.chat.summary", status: .awaitingApproval,
        sourceIDs: inbox[index].sourceIDs, originInboxID: id)
      let before = inbox[index]
      let reopen: @MainActor () -> Void = {
        guard let entry = self.inbox.firstIndex(where: { $0.id == id }) else { return }
        self.inbox[entry].workID = before.workID
        self.inbox[entry].outcome = before.outcome
      }
      guard saveAutomation(proposal, onRefused: reopen) else { return nil }
      work.append(proposal)
    }
    inbox[index].workID = workID
    inbox[index].outcome = .accepted
    feedbackKey = nil
    return workID
  }

  /// Task From Inbox.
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
    inbox[index].outcome = .accepted
    feedbackKey = nil
    return workID
  }
}
