import Foundation
import Observation

extension PrototypeStore {
  /// Queued Main Triggers.
  public var queuedMainTriggers: [ConversationQueue.Item] { mainQueue.queuedItems }
  /// Next Main Trigger.
  public var nextMainTrigger: ConversationQueue.Item? { mainQueue.nextReady() }
  /// Urgent Notice.
  public var urgentNotice: UrgentNotice? {
    urgentNotices.first { inboxItem($0.inboxID) != nil }
  }

  /// Inbox For Main Trigger.
  public func inboxForMainTrigger(id: String) -> PrototypeInboxItem? {
    guard let inboxID = triggerInbox[id] else { return nil }
    return inboxItem(inboxID)
  }

  /// Main Trigger Has Inbox.
  public func mainTriggerHasInbox(id: String) -> Bool { triggerInbox[id] != nil }

  /// Begin Main Work.
  @discardableResult
  public func beginMainWork(group: String) -> Bool { mainQueue.beginWork(group: group) }

  /// Finish Main Work.
  @discardableResult
  public func finishMainWork(group: String) -> Bool { mainQueue.finishWork(group: group) }

  /// Enqueue Main Trigger.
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

  /// Acknowledge Urgent Notice.
  public func acknowledgeUrgentNotice(id: String) {
    urgentNotices.removeAll { $0.id == id }
  }

  /// Resolve Main Trigger.
  public func resolveMainTrigger(id: String) {
    mainQueue.resolve(id: id)
    triggerInbox[id] = nil
    urgentNotices.removeAll { $0.id == id }
  }
}
