import Foundation

extension PrototypeStore {
  /// Projects.
  public var projects: [PersonalProject] { personalWork.projects }
  /// Documents.
  public var documents: [PersonalDocument] { personalWork.documents }

  /// Project.
  public func project(_ id: UUID?) -> PersonalProject? {
    projects.first { $0.id == id }
  }

  /// Document.
  public func document(_ id: UUID) -> PersonalDocument? {
    documents.first { $0.id == id }
  }

  /// Task Labels.
  public var taskLabels: [String] {
    var keys = Set<String>()
    return work.filter { $0.section == .tasks }.flatMap { $0.taskProperties.labels }
      .filter { keys.insert($0.lowercased()).inserted }
      .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
  }

  /// Save Project.
  @discardableResult
  public func saveProject(_ draft: PersonalProject, replacing original: PersonalProject? = nil)
    -> Bool
  {
    let existing = project(draft.id)
    guard original == existing else { return personalWorkFailure("personal.error.changed") }
    var project = draft
    project.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...160).contains(project.title.count), project.summary.count <= 2_000,
      !projects.contains(where: {
        $0.id != draft.id && $0.title.localizedCaseInsensitiveCompare(project.title) == .orderedSame
      })
    else { return personalWorkFailure("project.error.invalid") }
    var next = personalWork
    next.projects.removeAll { $0.id == draft.id }
    next.projects.append(project)
    return updatePersonalWork(next)
  }

  /// Delete Project.
  @discardableResult
  public func deleteProject(_ id: UUID) -> Bool {
    guard project(id) != nil else { return personalWorkFailure("personal.error.changed") }
    var next = personalWork
    next.projects.removeAll { $0.id == id }
    for index in next.tasks.indices where next.tasks[index].taskProperties.projectID == id {
      next.tasks[index].savedTaskProperties?.projectID = nil
    }
    for index in next.documents.indices where next.documents[index].projectID == id {
      next.documents[index].projectID = nil
      next.documents[index].updatedAt = .now
    }
    guard updatePersonalWork(next) else { return false }
    for index in work.indices where work[index].taskProperties.projectID == id {
      work[index].savedTaskProperties?.projectID = nil
    }
    return true
  }

  /// Save Document.
  @discardableResult
  public func saveDocument(
    _ draft: PersonalDocument, replacing original: PersonalDocument? = nil,
    importing attachments: [DocumentAttachmentInput] = [], linkingTaskID: String? = nil
  ) async -> Bool {
    let existing = document(draft.id)
    guard existing == original else { return personalWorkFailure("personal.error.changed") }
    let oldAttachments = existing?.attachments ?? []
    let incoming = attachments.map(\.metadata)
    var document = draft
    document.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
    document.summary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
    document.normalizeArtifactContent()
    document.updatedAt = .now
    let oldLinks = Set(existing?.linkedDocumentIDs ?? [])
    let tabBytes = document.tabs.reduce(0) { $0 + $1.body.utf8.count }
    guard (1...160).contains(document.title.count), document.body.utf8.count <= 250_000,
      document.summary.count <= 2_000, (1...12).contains(document.tabs.count),
      document.tabs.allSatisfy({ $0.title.count <= 80 }), tabBytes <= 250_000,
      draft.projectID == nil || project(draft.projectID) != nil,
      Set(draft.linkedDocumentIDs).count == draft.linkedDocumentIDs.count,
      draft.linkedDocumentIDs.allSatisfy({
        $0 != draft.id && (oldLinks.contains($0) || self.document($0) != nil)
      }),
      Set(document.attachments.map(\.id)).count == document.attachments.count,
      document.attachments.count <= 30,
      document.attachments.allSatisfy({ oldAttachments.contains($0) || incoming.contains($0) }),
      incoming.allSatisfy({ document.attachments.contains($0) && !oldAttachments.contains($0) }),
      document.attachments.reduce(0, { $0 + $1.byteCount })
        <= DocumentAttachmentInput.documentByteLimit
    else { return personalWorkFailure() }

    var next = personalWork
    next.documents.removeAll { $0.id == draft.id }
    next.documents.insert(document, at: 0)
    var linkedTask: PrototypeWorkItem?
    if let linkingTaskID {
      guard let index = work.firstIndex(where: { $0.id == linkingTaskID && $0.section == .tasks })
      else { return personalWorkFailure("personal.error.changed") }
      var task = work[index]
      if !task.documentIDs.contains(draft.id) {
        task.savedDocumentIDs = task.documentIDs + [draft.id]
        next.upsert(task)
        linkedTask = task
      }
    }
    let removed = Set(oldAttachments.map(\.id)).subtracting(document.attachments.map(\.id))
    guard await updatePersonalFiles(next, importing: attachments, removing: removed)
    else { return false }
    if let task = linkedTask, let index = work.firstIndex(where: { $0.id == task.id }) {
      work[index] = task
    }
    return true
  }

  /// Delete Document.
  @discardableResult
  public func deleteDocument(_ id: UUID) async -> Bool {
    guard let document = document(id) else { return personalWorkFailure("personal.error.changed") }
    var next = personalWork
    next.documents.removeAll { $0.id == id }
    return await updatePersonalFiles(next, removing: Set(document.attachments.map(\.id)))
  }

  /// Set Document Link.
  @discardableResult
  public func setDocumentLink(_ documentID: UUID, onTask id: String, linked: Bool) -> Bool {
    guard let index = work.firstIndex(where: { $0.id == id && $0.section == .tasks }),
      !linked || document(documentID) != nil
    else { return personalWorkFailure("personal.error.changed") }
    var task = work[index]
    if task.documentIDs.contains(documentID) == linked { return true }
    task.savedDocumentIDs =
      linked
      ? task.documentIDs + [documentID] : task.documentIDs.filter { $0 != documentID }
    guard savePersonalTask(task) else { return false }
    work[index] = task
    return true
  }

  /// Attachment Data.
  public func attachmentData(_ attachmentID: UUID, in documentID: UUID) async throws -> Data {
    guard document(documentID)?.attachments.contains(where: { $0.id == attachmentID }) == true
    else { throw PersonalWorkError.unavailable }
    if let personalPersistence {
      return try await personalPersistence.data(for: attachmentID)
    }
    guard let bytes = transientAttachments[attachmentID] else {
      throw PersonalWorkError.unavailable
    }
    return bytes
  }

  /// Clear Personal Work.
  @discardableResult
  public func clearPersonalWork() async -> Bool {
    let attachmentIDs = personalWork.documents.flatMap(\.attachments).map(\.id)
    // This clears what the confirmation names; Automations are deleted on their own pages.
    var cleared = PersonalWorkSnapshot()
    cleared.savedAutomations = personalWork.savedAutomations
    cleared.removedFixtureTaskIDs = personalWork.removedFixtureTaskIDs.filter { id in
      PrototypeFixtures.work.contains { $0.id == id && $0.section == .automations }
    }
    guard await updatePersonalFiles(cleared, removing: Set(attachmentIDs)) else { return false }
    let fixtureTasks = PrototypeFixtures.work.filter { $0.section == .tasks }
    work.removeAll { $0.section == .tasks }
    if scenario == .samples { work.append(contentsOf: fixtureTasks) }
    for index in inbox.indices {
      if let workID = inbox[index].workID, item(workID) == nil { inbox[index].workID = nil }
    }
    return true
  }

  func validatedTask(_ candidate: PrototypeWorkItem) -> PrototypeWorkItem? {
    let title = candidate.customTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let note = candidate.customSummary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    var properties = candidate.taskProperties
    var seen = Set<String>()
    properties.labels = properties.labels.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    guard (1...160).contains(title.count), note.count <= 2_000,
      PrototypeTaskBadge(section: .tasks, status: candidate.status) != nil,
      candidate.dueDate?.timeIntervalSinceReferenceDate.isFinite != false,
      properties.labels.count <= 20, properties.labels.allSatisfy({ $0.count <= 40 }),
      properties.projectID == nil || project(properties.projectID) != nil
    else { return nil }
    var task = candidate
    task.customTitle = title
    task.customSummary = note
    task.savedTaskProperties = properties
    return task
  }

  /// Keeps an Automation the user created or changed; false when storage refuses the write.
  func saveAutomation(_ automation: PrototypeWorkItem) -> Bool {
    var items = personalWork.automations
    if let index = items.firstIndex(where: { $0.id == automation.id }) {
      items[index] = automation
    } else {
      items.insert(automation, at: 0)
    }
    var next = personalWork
    next.savedAutomations = items
    return updatePersonalWork(next)
  }

  func removeAutomation(_ id: String) -> Bool {
    var next = personalWork
    next.savedAutomations = personalWork.automations.filter { $0.id != id }
    if PrototypeFixtures.work.contains(where: { $0.id == id }) {
      next.removedFixtureTaskIDs.insert(id)
    }
    return updatePersonalWork(next)
  }

  @discardableResult
  func savePersonalTask(_ task: PrototypeWorkItem) -> Bool {
    var next = personalWork
    next.upsert(task)
    return updatePersonalWork(next)
  }

  @discardableResult
  func updatePersonalWork(
    _ snapshot: PersonalWorkSnapshot, importing attachments: [DocumentAttachmentInput] = [],
    removing attachmentIDs: Set<UUID> = []
  ) -> Bool {
    guard !personalWorkUnavailable, !personalWorkLoading, !personalWritePending else {
      return personalWorkFailure()
    }
    var next = snapshot
    next.revision = UUID()
    if let personalPersistence {
      // Show the change at once; a failed write restores what storage holds.
      enqueue(
        next, replacing: personalWork, importing: attachments, removing: attachmentIDs,
        in: personalPersistence)
    } else {
      for attachment in attachments {
        transientAttachments[attachment.metadata.id] = attachment.bytes
      }
      for id in attachmentIDs { transientAttachments[id] = nil }
    }
    personalWork = next
    return true
  }

  private func enqueue(
    _ next: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>,
    in persistence: any PersonalWorkPersistence
  ) {
    let earlier = personalCommit
    let generation = personalGeneration
    personalCommit = Task {
      await earlier?.value
      guard generation == personalGeneration else { return }
      do {
        try await persistence.commit(
          next, replacing: previous, importing: attachments, removing: attachmentIDs)
      } catch {
        await restorePersonalWork(after: error)
      }
    }
  }

  private func restorePersonalWork(after error: any Error) async {
    personalGeneration += 1
    if let latest = try? await personalPersistence?.load() {
      adoptPersonalWork(latest)
    } else {
      personalWorkUnavailable = true
    }
    if case PersonalWorkError.stale = error {
      personalWorkFailure("personal.error.changed")
    } else if case PersonalWorkError.full = error {
      personalWorkFailure("personal.error.full")
    } else {
      personalWorkFailure()
    }
  }

  private func updatePersonalFiles(
    _ snapshot: PersonalWorkSnapshot, importing attachments: [DocumentAttachmentInput] = [],
    removing attachmentIDs: Set<UUID>
  ) async -> Bool {
    guard let personalPersistence else {
      return updatePersonalWork(snapshot, importing: attachments, removing: attachmentIDs)
    }
    guard !personalWorkUnavailable, !personalWorkLoading, !personalWritePending else {
      return personalWorkFailure()
    }
    personalWritePending = true
    defer { personalWritePending = false }
    let generation = personalGeneration
    await personalCommit?.value
    guard generation == personalGeneration else { return false }
    let previous = personalWork
    var next = snapshot
    next.revision = UUID()
    do {
      try await personalPersistence.commit(
        next, replacing: previous, importing: attachments, removing: attachmentIDs)
      personalWork = next
      return true
    } catch {
      await restorePersonalWork(after: error)
      return false
    }
  }

  func adoptPersonalWork(_ loaded: PersonalWorkSnapshot) {
    var latest = loaded
    for index in latest.documents.indices {
      latest.documents[index].normalizeArtifactContent()
    }
    let previous = personalWork.tasks + personalWork.automations
    let stored = latest.tasks + latest.automations
    let replacedIDs = Set((previous + stored).map(\.id))
    work.removeAll {
      replacedIDs.contains($0.id) || latest.removedFixtureTaskIDs.contains($0.id)
    }
    if scenario == .samples {
      let restoredFixtures = PrototypeFixtures.work.filter { fixture in
        [.tasks, .automations].contains(fixture.section)
          && !latest.removedFixtureTaskIDs.contains(fixture.id)
          && deletedAutomations[fixture.id] == nil
          && !stored.contains { $0.id == fixture.id }
          && !work.contains { $0.id == fixture.id }
      }
      work.append(contentsOf: restoredFixtures)
    }
    work.insert(contentsOf: stored, at: 0)
    personalWork = latest
    for index in inbox.indices {
      if let task = latest.tasks.first(where: { $0.originInboxID == inbox[index].id }) {
        inbox[index].workID = task.id
      } else if let workID = inbox[index].workID, item(workID) == nil {
        inbox[index].workID = nil
      }
    }
    resolveInboxForApprovedAutomations()
  }

  /// Inbox decisions live in memory, so a stored approval has to settle its proposal again.
  func resolveInboxForApprovedAutomations() {
    for automation in personalWork.automations
    where [.approvedDemo, .paused].contains(automation.status) {
      resolveInbox(forWork: automation.id, as: .accepted)
    }
  }

  @discardableResult
  func personalWorkFailure(_ key: String = "personal.error.save") -> Bool {
    feedbackKey = key
    return false
  }
}

extension PersonalWorkSnapshot {
  fileprivate mutating func upsert(_ task: PrototypeWorkItem) {
    if let index = tasks.firstIndex(where: { $0.id == task.id }) {
      tasks[index] = task
    } else {
      tasks.insert(task, at: 0)
    }
  }
}
