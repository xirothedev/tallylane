import Foundation

enum IdentityProvider: String, Decodable {
  case apple
  case google
}

struct IdentitySignInMethod: Decodable {
  let id: UUID
  let provider: IdentityProvider
  let original: Bool
}

struct IdentityProfile: Decodable {
  let accountId: UUID
  let signInMethods: [IdentitySignInMethod]
}

struct IdentitySession: Decodable {
  let accessToken: String
  let refreshToken: String
  let accessExpiresAt: String
  let refreshExpiresAt: String
}

struct IdentityLink: Decodable {
  let id: UUID
  let provider: IdentityProvider
  let status: String
  let expiresAt: String
}

struct IdentityUnlink: Decodable {
  let status: Int
  let body: String?
}

struct IdentityDeletionPreparation: Decodable {
  let id: UUID
  let receipt: String
  let expiresAt: String
}

struct IdentityDeletionStep: Decodable {
  let kind: String
  let status: String
}

struct IdentityDeletionStatus: Decodable {
  let id: UUID
  let status: String
  let steps: [IdentityDeletionStep]
}

struct IdentityConflict: Decodable {
  let code: String
  let requestId: UUID
}

struct IdentityLifecycle: Decodable {
  let pendingLink: IdentityLink
  let confirmedLink: IdentityLink
  let unlink: IdentityUnlink
  let deletionPreparation: IdentityDeletionPreparation
  let deletionStatus: IdentityDeletionStatus
  let conflict: IdentityConflict
}

enum IdentitySupportState: String, Decodable {
  case open
  case canceled
  case expired
}

struct IdentitySupportRequest: Decodable {
  let reference: UUID
  let status: IdentitySupportState
  let openedAt: String
  let expiresAt: String
  let closedAt: String?
}

struct IdentitySupport: Decodable {
  let open: IdentitySupportRequest
  let expired: IdentitySupportRequest
}

struct IdentityContract: Decodable {
  let lifecycle: IdentityLifecycle
  let profile: IdentityProfile
  let session: IdentitySession
  let support: IdentitySupport
}

let fixture = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let contract = try JSONDecoder().decode(IdentityContract.self, from: fixture)
let iso8601 = ISO8601DateFormatter()
iso8601.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

precondition(contract.profile.signInMethods.count == 1)
precondition(contract.profile.signInMethods.first?.provider == .google)
precondition(contract.profile.signInMethods.first?.original == true)
precondition(contract.session.accessToken.count == 43)
precondition(contract.session.refreshToken.count == 43)
precondition(iso8601.date(from: contract.session.accessExpiresAt) != nil)
precondition(iso8601.date(from: contract.session.refreshExpiresAt) != nil)
precondition(contract.lifecycle.pendingLink.status == "pending")
precondition(contract.lifecycle.pendingLink.id == contract.lifecycle.confirmedLink.id)
precondition(contract.lifecycle.confirmedLink.status == "confirmed")
precondition(contract.lifecycle.unlink.status == 204 && contract.lifecycle.unlink.body == nil)
precondition(contract.lifecycle.deletionPreparation.receipt.count == 43)
precondition(contract.lifecycle.deletionPreparation.id == contract.lifecycle.deletionStatus.id)
precondition(contract.lifecycle.deletionStatus.steps.first?.status == "failed")
precondition(contract.lifecycle.conflict.code == "CONFLICT")
precondition(contract.support.open.status == .open && contract.support.open.closedAt == nil)
precondition(contract.support.expired.status == .expired)
precondition(contract.support.open.reference == contract.support.expired.reference)
precondition(contract.support.expired.closedAt == contract.support.open.expiresAt)
precondition(iso8601.date(from: contract.support.open.openedAt) != nil)
print("Swift decoded the v1 App account, session, lifecycle and support fixtures.")
