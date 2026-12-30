import Foundation
import Observation

/// UI-facing service for SePay connections and the server transaction feed.
///
/// Refreshes always call the server. A successful response updates the durable cache; when a
/// refresh fails, previously cached rows may stay visible with an explicit stale/network banner.
@MainActor @Observable
final class SepayAccountModel {
  private let client: SepayAPIClient?
  private let bankHub: BankHubAPIClient?
  private let cache: ServerCache?

  private(set) var connections: [SepayConnection] = []
  private(set) var transactions: [SepayTransaction] = []
  private(set) var nextCursor: String?
  private(set) var credentials: SepayConnectionCredentials?
  private(set) var bankHubStatus: BankHubStatus?
  private(set) var lastSyncedAt: Date?
  private(set) var isLoading = false
  private(set) var lastError: ServerRequestError?
  private(set) var usingCachedData = false

  var isConfigured: Bool { client != nil }

  init(
    client: SepayAPIClient? = nil,
    bankHub: BankHubAPIClient? = nil,
    cache: ServerCache? = nil
  ) {
    self.client = client
    self.bankHub = bankHub
    self.cache = cache
  }

  static func live() -> SepayAccountModel {
    let api = ServerAPIConfiguration.makeClient()
    let client = api.map { SepayAPIClient(api: $0) }
    let bankHub = api.map { BankHubAPIClient(api: $0) }
    return SepayAccountModel(
      client: client, bankHub: bankHub, cache: ServerAPIConfiguration.makeCache())
  }

  func loadCache() {
    guard let cache else { return }
    do {
      connections = try cache.loadConnections()
      transactions = try cache.loadTransactions()
      nextCursor = try cache.transactionFeedCursor()
      lastSyncedAt = try cache.transactionSyncDate()
      usingCachedData = try cache.hasStaleSepayRows()
    } catch {
      lastError = .failed
    }
  }

  func refresh() async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isLoading = true
    defer { isLoading = false }
    do {
      async let connectionsRequest = client.listConnections()
      async let feedRequest = client.transactions(limit: 100)
      let (loadedConnections, feed) = try await (connectionsRequest, feedRequest)
      if let cache {
        try cache.saveConnections(loadedConnections)
        try cache.replaceTransactions(feed.items, nextCursor: feed.next)
      }
      connections = loadedConnections
      reconcileCredentials(with: loadedConnections)
      transactions = feed.items
      nextCursor = feed.next
      if let bankHub {
        bankHubStatus = try? await bankHub.status()
      }
      lastSyncedAt = Date()
      usingCachedData = false
      lastError = nil
    } catch {
      fail(ServerRequestError(error))
    }
  }

  func loadMoreTransactions() async {
    guard !isLoading else { return }
    guard let client, let cursor = nextCursor else { return }
    isLoading = true
    defer { isLoading = false }
    do {
      let page = try await client.transactions(cursor: cursor, limit: 100)
      let existing = Set(transactions.map(\.id))
      let appended = page.items.filter { !existing.contains($0.id) }
      if let cache {
        try cache.appendTransactions(appended, nextCursor: page.next)
      }
      transactions.append(contentsOf: appended)
      nextCursor = page.next
      lastSyncedAt = Date()
      lastError = nil
    } catch {
      fail(ServerRequestError(error))
    }
  }

  func createConnection(label: String?) async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isLoading = true
    defer { isLoading = false }
    do {
      let issued = try await client.createConnection(label: label)
      let updated = [issued.connection] + connections.filter { $0.id != issued.connection.id }
      commitConnections(updated) {
        self.connections = updated
        self.credentials = issued
      }
    } catch {
      fail(ServerRequestError(error))
    }
  }

  func rotateConnection(id: UUID) async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isLoading = true
    defer { isLoading = false }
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
      fail(ServerRequestError(error))
    }
  }

  func revokeConnection(id: UUID) async {
    guard !isLoading else { return }
    guard let client else {
      fail(.notConfigured)
      return
    }
    isLoading = true
    defer { isLoading = false }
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
      fail(ServerRequestError(error))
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
    usingCachedData = false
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
      try persistConnections(updated)
    } catch {
      apply()
      lastSyncedAt = Date()
      fail(ServerRequestError(error))
      return
    }
    apply()
    lastSyncedAt = Date()
    usingCachedData = false
    lastError = nil
  }

  private func persistConnections(_ updated: [SepayConnection]) throws {
    guard let cache else { return }
    try cache.saveConnections(updated)
  }

  private func fail(_ error: ServerRequestError) {
    try? cache?.markSePayStale()
    lastError = error
    if !connections.isEmpty || !transactions.isEmpty {
      usingCachedData = true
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
