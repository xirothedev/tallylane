import GoogleSignIn
import Network
import Observation
import UIKit

/// Whether the person may use the app: signed in to an App account and online.
@MainActor @Observable final class AuthModel {
  enum Failure: Equatable {
    case notConfigured
    case failed
  }

  enum DeletionFailure: Equatable {
    case wrongAccount
    case failed
  }

  private(set) var isSignedIn: Bool
  private(set) var isDeletingAccount = false
  var deletionFailure: DeletionFailure?
  private(set) var isOnline = true
  private(set) var isSigningIn = false
  private(set) var failure: Failure?

  @ObservationIgnored private let store: any SessionStoring
  @ObservationIgnored private let monitor = NWPathMonitor()

  init(store: any SessionStoring = KeychainSessionStore()) {
    self.store = store
    isSignedIn = store.load() != nil
    monitor.pathUpdateHandler = { [weak self] path in
      let online = path.status == .satisfied
      Task { @MainActor in self?.isOnline = online }
    }
    monitor.start(queue: .global(qos: .utility))
  }

  deinit { monitor.cancel() }

  func signIn() async {
    guard !isSigningIn else { return }
    guard let baseURL = ServerAPIConfiguration.baseURL, let presenter = Self.presenter() else {
      failure = .notConfigured
      return
    }
    isSigningIn = true
    failure = nil
    defer { isSigningIn = false }
    let api = IdentityAPI(baseURL: baseURL)
    do {
      let challenge = try await api.googleChallenge()
      let result = try await GIDSignIn.sharedInstance.signIn(
        withPresenting: presenter, hint: nil, additionalScopes: nil, nonce: challenge.nonce)
      guard let proof = result.user.idToken?.tokenString else {
        failure = .failed
        return
      }
      let session = try await api.exchange(challengeID: challenge.challengeId, proof: proof)
      try store.save(session)
      isSignedIn = true
    } catch let error as GIDSignInError where error.code == .canceled {
    } catch {
      failure = .failed
    }
    // Only the Tallylane session is kept.
    GIDSignIn.sharedInstance.signOut()
  }

  func signOut() async {
    if let baseURL = ServerAPIConfiguration.baseURL, let session = store.load() {
      try? await IdentityAPI(baseURL: baseURL).logout(accessToken: session.accessToken)
    }
    sessionEnded()
  }

  /// Deletes the App account after the person signs in with Google once more.
  func deleteAccount() async {
    guard !isDeletingAccount else { return }
    guard let baseURL = ServerAPIConfiguration.baseURL, let presenter = Self.presenter() else {
      deletionFailure = .failed
      return
    }
    isDeletingAccount = true
    deletionFailure = nil
    defer { isDeletingAccount = false }
    do {
      let accessToken = try await ServerAPIConfiguration.session.accessToken()
      try await IdentityAPI(baseURL: baseURL).deleteAccount(accessToken: accessToken) { nonce in
        let result = try await GIDSignIn.sharedInstance.signIn(
          withPresenting: presenter, hint: nil, additionalScopes: nil, nonce: nonce)
        guard let proof = result.user.idToken?.tokenString else {
          throw ServerAPIError.invalidResponse
        }
        return proof
      }
      // Withdraws the Google grant; the account is already gone if this fails.
      try? await GIDSignIn.sharedInstance.disconnect()
      LegacyPersonalWork.forApp.discard()
      sessionEnded()
    } catch let error as GIDSignInError where error.code == .canceled {
    } catch ServerAPIError.unauthorized {
      deletionFailure = .wrongAccount
    } catch {
      deletionFailure = .failed
    }
    GIDSignIn.sharedInstance.signOut()
  }

  /// Forgets the session and everything cached for that account.
  func sessionEnded() {
    store.clear()
    try? ServerAPIConfiguration.sharedCache()?.invalidateAll()
    isSignedIn = false
  }

  private static func presenter() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var controller = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
    while let presented = controller?.presentedViewController { controller = presented }
    return controller
  }
}
