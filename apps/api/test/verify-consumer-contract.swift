import Foundation

struct IdentityContract: Decodable {
  struct Profile: Decodable {
    struct SignInMethod: Decodable {
      enum Provider: String, Decodable {
        case apple
        case google
      }

      let id: UUID
      let provider: Provider
      let original: Bool
    }

    let accountId: UUID
    let signInMethods: [SignInMethod]
  }

  struct Session: Decodable {
    let accessToken: String
    let refreshToken: String
    let accessExpiresAt: String
    let refreshExpiresAt: String
  }

  struct Lifecycle: Decodable {
    struct Link: Decodable {
      let id: UUID
      let provider: Profile.SignInMethod.Provider
      let status: String
      let expiresAt: String
    }

    struct Unlink: Decodable {
      let status: Int
      let body: String?
    }

    struct DeletionPreparation: Decodable {
      let id: UUID
      let receipt: String
      let expiresAt: String
    }

    struct DeletionStatus: Decodable {
      struct Step: Decodable {
        let kind: String
        let status: String
      }

      let id: UUID
      let status: String
      let steps: [Step]
    }

    struct Conflict: Decodable {
      let code: String
      let requestId: UUID
    }

    let pendingLink: Link
    let confirmedLink: Link
    let unlink: Unlink
    let deletionPreparation: DeletionPreparation
    let deletionStatus: DeletionStatus
    let conflict: Conflict
  }

  struct Support: Decodable {
    struct Request: Decodable {
      enum State: String, Decodable {
        case open, canceled, expired
      }

      let reference: UUID
      let status: State
      let openedAt: String
      let expiresAt: String
      let closedAt: String?
    }

    let open: Request
    let expired: Request
  }

  let lifecycle: Lifecycle
  let profile: Profile
  let session: Session
  let support: Support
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
