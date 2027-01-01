import Foundation
import Observation

/// UI-facing service for SePay connections and the server transaction feed.
///
/// Refreshes always call the server.
///
/// A successful response updates the durable cache; when a
/// refresh fails, previously cached rows may stay visible with an explicit stale/network banner.
@MainActor @Observable
final class SepayAccountModel {
  private let client: SepayAPIClient?
  private let bankHub: BankHubAPIClient?
  private let openCache: () -> ServerCache?
  private var cache: ServerCache? { openCache() }

  @ObservationIgnored private var hasLoaded = false
  @ObservationIgnored private var feedRefreshedAt: Date?
  private var refreshTask: Task<Void, Never>?
  private var isChangingConnections = false
  private var isLoadingMore = false
  /// False once anything suggests the loaded rows no longer match the server.
  private var feedIsCurrent = false

  private(set) var connections: [SepayConnection] = []
  /// Rows in feed order, which is the order the server received them.
  private(set) var transactions: [SepayTransaction] = [] {
    didSet {
      newestFirst = transactions.sorted { $0.occurredDate > $1.occurredDate }
      pendingReview = newestFirst.filter(\.needsReview)
    }
  }
  /// The same rows by when they happened.
  private(set) var newestFirst: [SepayTransaction] = []
  private(set) var pendingReview: [SepayTransaction] = []
  private(set) var nextCursor: String?
  private(set) var credentials: SepayConnectionCredentials?
  private(set) var bankHubStatus: BankHubStatus?
  private(set) var lastSyncedAt: Date?
  private(set) var lastError: ServerRequestError?
  /// Why the last review was not saved, while the loaded rows are still current.
  private(set) var reviewError: ServerRequestError?
  private(set) var isShowingStaleCache = false
  private(set) var isSaving = false

  var isConfigured: Bool { client != nil }
  var isLoading: Bool { refreshTask != nil || isChangingConnections || isLoadingMore }

  init(
    client: SepayAPIClient? = nil,
    bankHub: BankHubAPIClient? = nil,
    cache: @autoclosure @escaping () -> ServerCache? = nil
  ) {
    self.client = client
    self.bankHub = bankHub
    self.openCache = cache
  }

  static func live() -> SepayAccountModel {
    let api = ServerAPIConfiguration.makeClient()
    let client = api.map { SepayAPIClient(api: $0) }
    let bankHub = api.map { BankHubAPIClient(api: $0) }
    return SepayAccountModel(
      client: client, bankHub: bankHub, cache: ServerAPIConfiguration.sharedCache())
  }

  /// Without a server there is no signed-in account, so saved bank rows stay hidden.
  func loadCache() {
    guard !hasLoaded, isConfigured, let cache else { return }
    do {
      connections = try cache.loadConnections()
      transactions = try cache.loadTransactions()
      nextCursor = try cache.transactionFeedCursor()
      lastSyncedAt = try cache.transactionSyncDate()
      isShowingStaleCache = try cache.hasStaleSepayRows()
      feedIsCurrent = lastSyncedAt != nil && !isShowingStaleCache
      hasLoaded = true
    } catch {
      lastError = .failed
    }
  }

  /// Shows saved rows at once, then asks the server unless it answered within the last minute.
  func refreshIfNeeded() async {
    loadCache()
    if feedIsCurrent, let feedRefreshedAt, abs(feedRefreshedAt.timeIntervalSinceNow) < 60 {
      return
    }
    await refresh()
  }

  /// Totals need every page, so this follows the feed to its end within a fixed bound.
  ///
  /// Screens share one refresh, and leaving a screen does not cancel it.
  func refresh() async {
    if let refreshTask {
      await refreshTask.value
      return
    }
    guard let client else {
      fail(.notConfigured)
      return
    }
    // A connection change in progress knows more than a list requested now.
    let includesConnections = !isChangingConnections
    let task = Task {
      await loadFeed(client, includesConnections: includesConnections)
      refreshTask = nil
    }
    refreshTask = task
    await task.value
  }

  private func loadFeed(_ client: SepayAPIClient, includesConnections: Bool) async {
    do {
      async let connectionsRequest = includesConnections ? client.listConnections() : nil
      var page = try await client.transactions(limit: 100)
      if let loaded = try await connectionsRequest {
        connections = loaded
        reconcileCredentials(with: loaded)
        try? cache?.saveConnections(loaded)
      }
      var items = page.items
      var pages = 1
      while let cursor = page.next, pages < 20 {
        // Rows already on screen stay until every page has arrived.
        if transactions.isEmpty { commitFeed(items, nextCursor: cursor) }
        page = try await client.transactions(cursor: cursor, limit: 100)
        items += page.items
        pages += 1
      }
      commitFeed(items, nextCursor: page.next)
      hasLoaded = true
      feedRefreshedAt = Date()
      feedIsCurrent = true
      isShowingStaleCache = false
      lastError = nil
    } catch {
      fail(error)
    }
  }

  /// Replaces the rows in one step, keeping a review saved while the pages were loading.
  private func commitFeed(_ items: [SepayTransaction], nextCursor: String?) {
    let known = Dictionary(transactions.map { ($0.id, $0) }) { first, _ in first }
    var seen: Set<UUID> = []
    let merged = items.filter { seen.insert($0.id).inserted }.map { item in
      guard let local = known[item.id],
        (local.review?.revision ?? 0) > (item.review?.revision ?? 0)
      else { return item }
      return local
    }
    transactions = merged
    self.nextCursor = nextCursor
    lastSyncedAt = Date()
    do {
      try cache?.replaceTransactions(merged, nextCursor: nextCursor)
    } catch {
      try? cache?.markSePayStale()
    }
  }

  func loadMoreTransactions() async {
    guard !isLoading, let client, let cursor = nextCursor else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    do {
      let page = try await client.transactions(cursor: cursor, limit: 100)
      // A refresh that finished meanwhile already moved past this page.
      guard nextCursor == cursor else { return }
      let existing = Set(transactions.map(\.id))
      let appended = page.items.filter { !existing.contains($0.id) }
      transactions.append(contentsOf: appended)
      nextCursor = page.next
      lastSyncedAt = Date()
      lastError = nil
      do {
        try cache?.appendTransactions(appended, nextCursor: page.next)
      } catch {
        try? cache?.markSePayStale()
      }
    } catch {
      fail(error)
    }
  }

  /// True when the rows shown are the whole feed as the server last reported it.
  var isComplete: Bool { feedIsCurrent && nextCursor == nil }

  func clearReviewError() {
    reviewError = nil
  }

  /// Records the owner's explicit choice.
  ///
  /// Each row is saved on its own and stops at a failure. A row changed elsewhere is loaded again, so the next attempt starts from its current state.
  @discardableResult
  func decide(_ decision: SepayDecision?, for ids: [UUID]) async -> Bool {
    guard !isSaving else { return false }
    guard let client else {
      reviewError = .notConfigured
      return false
    }
    isSaving = true
    defer { isSaving = false }
    reviewError = nil
    do {
      for id in ids {
        guard let current = transactions.first(where: { $0.id == id }) else { continue }
        let updated = try await client.review(
          id: id, decision: decision, baseRevision: current.review?.revision ?? 0)
        if let index = transactions.firstIndex(where: { $0.id == id }) {
          transactions[index] = updated
        }
        // The server has it; a failed local copy is replaced by the next refresh.
        try? cache?.updateTransaction(updated)
      }
      return true
    } catch is CancellationError {
      return false
    } catch {
      let failure = ServerRequestError(error)
      reviewError = failure
      if failure == .conflict || failure == .notFound {
        if let refreshTask { await refreshTask.value }
        await refresh()
      }
      return false
    }
  }

  func clearCredentials() {
    credentials = nil
  }

  /// Drops in-memory views of cached data after a full Server cache invalidation elsewhere.
  func resetAfterCacheInvalidation() {
    connections = []
    transactions = []
    nextCursor = nil
    credentials = nil
    lastSyncedAt = nil
    lastError = nil
    reviewError = nil
    feedRefreshedAt = nil
    feedIsCurrent = false
    isShowingStaleCache = false
  }

  /// Persists the server-confirmed connection list before publishing success state.
  ///
  /// If cache persistence fails, the in-memory server response (including one-time credentials)
  /// is still applied and the cache error is surfaced instead of announcing success.
  private func commitConnections(
    _ updated: [SepayConnection],
    apply: () -> Void
  ) {
    do {
      if let cache {
        try cache.saveConnections(updated)
      }
    } catch {
      apply()
      lastSyncedAt = Date()
      fail(error)
      return
    }
    apply()
    lastSyncedAt = Date()
    lastError = nil
    isShowingStaleCache = !transactions.isEmpty && !feedIsCurrent
  }

  /// A cancelled request leaves the last known state as it was.
  private func fail(_ error: any Error) {
    guard !(error is CancellationError) else { return }
    fail(ServerRequestError(error))
  }

  private func fail(_ error: ServerRequestError) {
    try? cache?.markSePayStale()
    feedIsCurrent = false
    lastError = error
    if !connections.isEmpty || !transactions.isEmpty {
      isShowingStaleCache = true
    }
  }

  private func reconcileCredentials(with connections: [SepayConnection]) {
    guard let current = credentials else { return }
    guard
      let updated = connections.first(where: { $0.id == current.connection.id }),
      updated.status == .active
    else {
      credentials = nil
      return
    }
    credentials = SepayConnectionCredentials(
      connection: updated, webhookURL: current.webhookURL, apiKey: current.apiKey)
  }
}

extension SepayAccountModel {
  /// Updates connections only, so opening settings never shortens the loaded feed.
  func refreshConnections() async {
    if let refreshTask { await refreshTask.value }
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isChangingConnections = true
    defer { isChangingConnections = false }
    do {
      let loaded = try await client.listConnections()
      commitConnections(loaded) {
        self.connections = loaded
        self.reconcileCredentials(with: loaded)
      }
      if let bankHub, let status = try? await bankHub.status() {
        bankHubStatus = status
      }
    } catch {
      fail(error)
    }
  }

  func createConnection(label: String?) async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isChangingConnections = true
    defer { isChangingConnections = false }
    do {
      let issued = try await client.createConnection(label: label)
      let updated = [issued.connection] + connections.filter { $0.id != issued.connection.id }
      commitConnections(updated) {
        self.connections = updated
        self.credentials = issued
      }
    } catch {
      fail(error)
    }
  }

  func rotateConnection(id: UUID) async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isChangingConnections = true
    defer { isChangingConnections = false }
    do {
      let issued = try await client.rotateConnection(id: id)
      let updated = connections.map {
        $0.id == issued.connection.id ? issued.connection : $0
      }
      commitConnections(updated) {
        self.connections = updated
        self.credentials = issued
      }
    } catch {
      fail(error)
    }
  }

  func revokeConnection(id: UUID) async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isChangingConnections = true
    defer { isChangingConnections = false }
    do {
      try await client.revokeConnection(id: id)
      let updated = try await client.listConnections()
      commitConnections(updated) {
        self.connections = updated
        if self.credentials?.connection.id == id {
          self.credentials = nil
        }
      }
    } catch {
      fail(error)
    }
  }
}
