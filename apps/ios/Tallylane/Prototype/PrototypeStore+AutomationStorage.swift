import Foundation

extension PrototypeStore {
  /// Keeps an Automation the user created or changed; false when storage refuses the write.
  func saveAutomation(
    _ automation: PrototypeWorkItem, onStored: (@MainActor () -> Void)? = nil,
    onRefused: (@MainActor () -> Void)? = nil
  ) -> Bool {
    var items = personalWork.automations
    if let index = items.firstIndex(where: { $0.id == automation.id }) {
      items[index] = automation
    } else {
      items.insert(automation, at: 0)
    }
    var next = personalWork
    next.savedAutomations = items
    return updatePersonalWork(next, effects: .init(stored: onStored, refused: onRefused))
  }

  func removeAutomation(
    _ id: String, onStored: @escaping @MainActor () -> Void,
    onRefused: @escaping @MainActor () -> Void
  ) -> Bool {
    var next = personalWork
    next.savedAutomations = personalWork.automations.filter { $0.id != id }
    if PrototypeFixtures.work.contains(where: { $0.id == id }) {
      next.removedFixtureTaskIDs.insert(id)
    }
    return updatePersonalWork(next, effects: .init(stored: onStored, refused: onRefused))
  }

  /// Inbox links and decisions live in memory, so stored work has to restore them.
  func linkInboxToStoredWork() {
    let fixtureIDs = Set(PrototypeFixtures.work.map(\.id))
    for index in inbox.indices {
      let origin = inbox[index].id
      if let task = personalWork.tasks.first(where: { $0.originInboxID == origin }) {
        inbox[index].workID = task.id
      } else if let automation = personalWork.automations.first(where: {
        $0.originInboxID == origin
      }) {
        inbox[index].workID = automation.id
        // A draft made from an Inbox item settled it; an edited sample did not.
        // A later decision, such as dismissing it, stands.
        if !fixtureIDs.contains(automation.id), inbox[index].outcome == .pending {
          inbox[index].outcome = .accepted
        }
      }
    }
    for automation in personalWork.automations
    where [.approvedDemo, .paused].contains(automation.status) {
      resolveInbox(forWork: automation.id, as: .accepted)
    }
  }
}
