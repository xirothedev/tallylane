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
  /// True when the last refresh stopped at its page limit with more changes waiting.
  private(set) var isIncomplete = false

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
    return AccountDataSyncModel(client: client, cache: ServerAPIConfiguration.sharedCache())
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
      let batch = try await collectChanges(client)
      if let cache {
        try cache.saveAccountChanges(batch.changes, cursor: batch.cursor)
        if !batch.drained { try cache.markAccountRecordsStale() }
      }
      applyToMemory(batch.changes)
      cursor = batch.cursor
      if batch.drained { lastSyncedAt = Date() }
      isIncomplete = !batch.drained
      isShowingStaleCache = false
      lastError = nil
    } catch is CancellationError {
      // The screen went away; what was last known still stands.
    } catch {
      try? cache?.markAccountRecordsStale()
      self.lastError = ServerRequestError(error)
      refreshStaleFlag()
    }
  }

  private struct ChangeBatch {
    let changes: [AccountDataChange]
    let cursor: String
    let drained: Bool
  }

  /// Reads the change feed from the saved cursor, up to a fixed number of pages.
  private func collectChanges(_ client: AccountDataAPIClient) async throws
    -> ChangeBatch
  {
    var current = cursor ?? cache.flatMap { try? $0.accountFeedCursor() }
    var collected: [AccountDataChange] = []
    for _ in 0..<50 {
      let page = try await client.feed(cursor: current, kind: nil, limit: 100)
      collected += page.changes
      if let next = page.next { current = next }
      if page.next == nil || !(page.hasMore ?? (page.changes.count >= 100)) {
        return .init(changes: collected, cursor: current ?? Self.initialCursor, drained: true)
      }
    }
    return .init(changes: collected, cursor: current ?? Self.initialCursor, drained: false)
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
      isIncomplete = false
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
      isIncomplete = false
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
