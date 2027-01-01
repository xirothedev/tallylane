import Foundation

/// Feature-flagged, incoming-only Bank Hub status.
///
/// The published contract keeps Bank Hub disabled and unverified in this phase; no bank or SePay
/// provider is called.
nonisolated struct BankHubStatus: Decodable, Equatable, Sendable {
  enum Provider: String, Decodable, Sendable {
    case bankHub = "bank_hub"
  }

  enum Mode: String, Decodable, Sendable {
    case incomingOnly = "incoming_only"
  }

  enum Verification: String, Decodable, Sendable {
    case unverified
  }

  enum Reason: String, Decodable, Sendable {
    case disabled
    case contractTermsCoverageUnverified = "contract_terms_coverage_unverified"
  }

  let enabled: Bool
  let provider: Provider
  let mode: Mode
  let verification: Verification
  let reason: Reason
}

nonisolated struct BankHubAPIClient: Sendable {
  let api: ServerAPIClient

  func status() async throws -> BankHubStatus {
    try await api.decode(
      BankHubStatus.self,
      method: "GET",
      path: "v1/me/bank-hub/status"
    )
  }
}
