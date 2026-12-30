import Foundation
import Observation

/// Server-first coordinator for Work, Inbox, Chat, Automation, Memory, and Artifact records.
///
/// The server change feed keeps a durable local cache coherent. Invalidation removes cached rows
/// and resets the cursor so the next refresh replays the authoritative server log.
@MainActor @Observable
final class AccountDataSyncModel {
  private let client: AccountDataAPIClient?
  private let cache: ServerCache?
  private var cursor: String?

  private(set) var recordsByKind: [AccountDataType: [AccountDataRecord]] = [:]
  private(set) var lastSyncedAt: Date?
  private(set) var lastError: ServerRequestError?
  private(set) var isRefreshing = false
  private(set) var usingCachedData = false

  var isConfigured: Bool { client != nil }

  init(client: AccountDataAPIClient? = nil, cache: ServerCache? = nil) {
    self.client = client
    self.cache = cache
  }

  static func live() -> AccountDataSyncModel {
    let api = ServerAPIConfiguration.makeClient()
    let client = api.map { AccountDataAPIClient(api: $0) }
    return AccountDataSyncModel(client: client, cache: ServerAPIConfiguration.makeCache())
  }

  func records(for kind: AccountDataType) -> [AccountDataRecord] {
    recordsByKind[kind] ?? []
  }

  func loadCache() {
    guard let cache else { return }
    do {
      let records = try cache.loadAccountRecords()
      recordsByKind = Dictionary(grouping: records, by: \.kind)
      cursor = try cache.accountFeedCursor()
      lastSyncedAt = try cache.accountSyncDate() ?? lastSyncedAt
    } catch {
      lastError = .failed
    }
  }

  func refresh() async {
    guard let client else {
      lastError = .notConfigured
      if recordsByKind.values.contains(where: { !$0.isEmpty }) { usingCachedData = true }
      return
    }
    isRefreshing = true
    defer { isRefreshing = false }
    do {
      var currentCursor: String? = cursor
      if currentCursor == nil, let cache {
        currentCursor = try? cache.accountFeedCursor()
      }
      var collected: [AccountDataChange] = []
      var pages = 0
      while pages < 50 {
        let page = try await client.feed(cursor: currentCursor, kind: nil, limit: 100)
        pages += 1
        collected.append(contentsOf: page.changes)
        if let next = page.next { currentCursor = next }
        if page.next == nil || page.changes.count < 100 || page.changes.isEmpty {
          break
        }
      }
      applyToMemory(collected)
      let nextCursor = collected.last?.seq ?? currentCursor
      try? cache?.saveAccountChanges(collected, cursor: nextCursor)
      cursor = nextCursor
      lastSyncedAt = Date()
      usingCachedData = false
      lastError = nil
    } catch {
      self.lastError = ServerRequestError(error)
      if recordsByKind.values.contains(where: { !$0.isEmpty }) {
        usingCachedData = true
      }
    }
  }

  func invalidate(kind: AccountDataType? = nil) {
    try? cache?.invalidateAccountData(kind: kind)
    if let kind {
      recordsByKind[kind] = nil
    } else {
      recordsByKind = [:]
    }
    cursor = nil
    lastSyncedAt = nil
    usingCachedData = false
    lastError = nil
  }

  private func applyToMemory(_ changes: [AccountDataChange]) {
    guard !changes.isEmpty else { return }
    var next = recordsByKind
    for change in changes {
      let record = change.record
      var list = next[record.kind] ?? []
      if record.deletedAt != nil {
        list.removeAll { $0.id == record.id }
      } else if let index = list.firstIndex(where: { $0.id == record.id }) {
        list[index] = record
      } else {
        list.append(record)
      }
      list.sort {
        if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
        return $0.id.uuidString < $1.id.uuidString
      }
      next[record.kind] = list
    }
    recordsByKind = next
  }
}
