import Foundation
import Observation

/// Coordinator for Server account data: Work, Inbox, Chat, Automation, Memory, and Artifacts.
///
/// The server change feed keeps the durable GRDB Server cache coherent. Invalidation removes
/// cached rows and resets the cursor so the next refresh replays the authoritative server log.
@MainActor @Observable
final class AccountDataSyncModel {
  private static let initialCursor = "0"

  private let client: AccountDataAPIClient?
  private let cache: ServerCache?
  private var cursor: String?
  private var tombstoneRevisions: [AccountDataType: [UUID: Int]] = [:]

  private(set) var recordsByKind: [AccountDataType: [AccountDataRecord]] = [:]
  private(set) var lastSyncedAt: Date?
  private(set) var lastError: ServerRequestError?
  private(set) var isRefreshing = false
  private(set) var isShowingStaleCache = false

  var isConfigured: Bool { client != nil }

  var totalRecordCount: Int {
    recordsByKind.values.reduce(0) { $0 + $1.count }
  }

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
      tombstoneRevisions = try cache.loadAccountTombstones()
      cursor = try cache.accountFeedCursor()
      lastSyncedAt = try cache.accountSyncDate() ?? lastSyncedAt
      isShowingStaleCache = try cache.hasStaleAccountRows()
    } catch {
      lastError = .failed
    }
  }

  func refresh() async {
    guard !isRefreshing else { return }
    guard let client else {
      lastError = .notConfigured
      try? cache?.markAccountRecordsStale()
      refreshStaleFlag()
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
      let nextCursor = currentCursor ?? Self.initialCursor
      if let cache {
        try cache.saveAccountChanges(collected, cursor: nextCursor)
      }
      applyToMemory(collected)
      cursor = nextCursor
      lastSyncedAt = Date()
      isShowingStaleCache = false
      lastError = nil
    } catch {
      try? cache?.markAccountRecordsStale()
      self.lastError = ServerRequestError(error)
      refreshStaleFlag()
    }
  }

  func invalidate(kind: AccountDataType? = nil) {
    guard let cache else {
      lastError = .failed
      return
    }
    do {
      try cache.invalidateAccountData(kind: kind)
      if let kind {
        recordsByKind[kind] = nil
        tombstoneRevisions[kind] = nil
      } else {
        recordsByKind = [:]
        tombstoneRevisions = [:]
      }
      cursor = nil
      lastSyncedAt = nil
      isShowingStaleCache = false
      lastError = nil
    } catch {
      lastError = ServerRequestError(error)
    }
  }

  /// Clears every cached server dataset and cursor (including SePay cache rows) and notifies live
  /// views so they drop their in-memory copies before the next server refresh.
  func invalidateServerCache() {
    guard let cache else {
      lastError = .failed
      return
    }
    do {
      try cache.invalidateAll()
      recordsByKind = [:]
      tombstoneRevisions = [:]
      cursor = nil
      lastSyncedAt = nil
      isShowingStaleCache = false
      lastError = nil
      NotificationCenter.default.post(name: .serverCacheDidInvalidateAll, object: nil)
    } catch {
      lastError = ServerRequestError(error)
    }
  }

  private func refreshStaleFlag() {
    let hasRecords = recordsByKind.values.contains { !$0.isEmpty }
    let hasStaleRows = cache.flatMap { try? $0.hasStaleAccountRows() } ?? false
    isShowingStaleCache = hasRecords || hasStaleRows
  }

  private func applyToMemory(_ changes: [AccountDataChange]) {
    guard !changes.isEmpty else { return }
    var next = recordsByKind
    var tombstones = tombstoneRevisions
    for change in changes {
      let record = change.record
      let live = next[record.kind]?.first { $0.id == record.id }
      let tombstone = tombstones[record.kind]?[record.id]
      let knownRevision = max(live?.revision ?? 0, tombstone ?? 0)
      if record.deletedAt != nil {
        guard record.revision >= knownRevision else { continue }
        next[record.kind]?.removeAll { $0.id == record.id }
        tombstones[record.kind, default: [:]][record.id] = record.revision
      } else {
        guard record.revision > knownRevision else { continue }
        tombstones[record.kind]?[record.id] = nil
        var list = next[record.kind] ?? []
        if let index = list.firstIndex(where: { $0.id == record.id }) {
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
    }
    recordsByKind = next
    tombstoneRevisions = tombstones
  }
}
