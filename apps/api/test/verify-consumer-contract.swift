import Foundation

struct IdentityContract: Decodable {
  struct Profile: Decodable {
    struct SignInMethod: Decodable {
      enum Provider: String, Decodable {
        case apple
        case google
      }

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

  let profile: Profile
  let session: Session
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
print("Swift decoded the v1 App account and session fixtures.")
