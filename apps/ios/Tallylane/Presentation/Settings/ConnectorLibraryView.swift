import AuthenticationServices
import SwiftUI
import TallylanePrototype

struct ConnectorLibraryView: View {
  enum Mode { case connectors, skills }

  let mode: Mode
  var showsClose = true
  var onSelect: ((String, Bool) -> Void)?
  var onSelectSkill: ((String) -> Void)?
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @State private var connectors: [ConnectorLink] = ConnectorLibraryView.localCatalog
  @State private var skills: [ConnectorSkill] = []
  @State private var message: LocalizedStringKey = "connector.status.unavailable"
  @State private var confirming: ConnectorLink?
  @State private var revoking: ConnectorLink?
  @State private var working = false
  @State private var webAuthorization = ConnectorWebAuthorization()

  var body: some View {
    NavigationStack {
      List {
        Text(message)
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .accessibilityIdentifier("connector.status")
        if mode == .connectors {
          ForEach(connectors) { connector in
            connectorRow(connector)
          }
        } else if skills.isEmpty {
          Text("skill.list.empty")
            .foregroundStyle(PrototypeTheme.secondaryText)
            .accessibilityIdentifier("skill.list.empty")
        } else {
          ForEach(skills) { skill in
            Button {
              onSelectSkill?(skill.title)
              dismiss()
            } label: {
              Text(verbatim: skill.title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("skill.row.\(skill.id)")
          }
        }
      }
      .navigationTitle(mode == .connectors ? "chat.plus.connectors" : "chat.plus.skills")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if showsClose {
          ToolbarItem(placement: .cancellationAction) {
            Button("action.close") { dismiss() }
          }
        }
      }
      .task { await refresh() }
      .confirmationDialog(
        "connector.consent.title",
        isPresented: Binding(
          get: { confirming != nil },
          set: { if !$0 { confirming = nil } }
        ),
        titleVisibility: .visible
      ) {
        Button("connector.consent.continue") {
          if let confirming { Task { await link(confirming) } }
        }
        Button("action.cancel", role: .cancel) { confirming = nil }
      } message: {
        Text("connector.consent.body")
      }
      .confirmationDialog(
        "connector.revoke.title",
        isPresented: Binding(
          get: { revoking != nil },
          set: { if !$0 { revoking = nil } }
        ),
        titleVisibility: .visible
      ) {
        Button("connector.revoke.action", role: .destructive) {
          if let revoking { Task { await revoke(revoking) } }
        }
        Button("action.cancel", role: .cancel) { revoking = nil }
      } message: {
        Text("connector.revoke.body")
      }
    }
  }

  private func connectorRow(_ connector: ConnectorLink) -> some View {
    Button {
      if connector.status == .linked {
        revoking = connector
      } else {
        confirming = connector
      }
    } label: {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: connectorName(connector.id))
          Text(verbatim: connectorStatus(connector.status))
            .font(.caption)
            .foregroundStyle(PrototypeTheme.secondaryText)
        }
        Spacer()
      }
      .frame(minHeight: 44)
    }
    .disabled(working || connector.status == .unavailable)
    .accessibilityIdentifier("connector.row.\(connector.id)")
  }

  private func connectorName(_ id: String) -> String {
    switch id {
    case "google-drive": locale.appString("connector.google-drive")
    case "google-calendar": locale.appString("connector.google-calendar")
    case "context7": locale.appString("connector.context7")
    default: id
    }
  }

  private func connectorStatus(_ status: ConnectorLink.Status) -> String {
    switch status {
    case .unlinked: locale.appString("connector.status.unlinked")
    case .unavailable: locale.appString("connector.status.unavailable")
    case .linked: locale.appString("connector.status.linked")
    }
  }

  private func refresh() async {
    guard let client = CloudAutomationConfiguration.connectors() else {
      connectors = Self.localCatalog
      skills = []
      message = "connector.status.unavailable"
      return
    }
    do {
      connectors = try await client.list().connectors
      skills = try await client.skills().skills
      message = "connector.status.server"
    } catch ConnectorClientError.unauthorized {
      message = "connector.status.signedOut"
    } catch {
      message = "connector.error"
    }
  }

  private func link(_ connector: ConnectorLink) async {
    confirming = nil
    guard let client = CloudAutomationConfiguration.connectors() else {
      message = "connector.status.unavailable"
      return
    }
    working = true
    defer { working = false }
    do {
      if connector.kind == "google" {
        let authorizationURL = try await client.authorizationURL(connector.id)
        switch await webAuthorization.authorize(url: authorizationURL, callbackScheme: "tallylane")
        {
        case .cancelled:
          return
        case .failed:
          message = "connector.error"
          return
        case .callback(let callbackURL):
          guard
            let components = URLComponents(
              url: callbackURL, resolvingAgainstBaseURL: false),
            components.scheme == "tallylane",
            components.host == "connector",
            components.path == "/callback",
            components.queryItems?.first(where: { $0.name == "connector" })?.value
              == connector.id,
            components.queryItems?.first(where: { $0.name == "status" })?.value == "linked"
          else {
            message = "connector.error"
            return
          }
        }
      } else {
        _ = try await client.link(connector.id)
      }
      await refresh()
      if let updated = connectors.first(where: { $0.id == connector.id }) {
        onSelect?(updated.id, updated.status == .linked)
      }
    } catch ConnectorClientError.unavailable {
      message = "connector.status.unavailable"
    } catch {
      message = "connector.error"
    }
  }

  private func revoke(_ connector: ConnectorLink) async {
    revoking = nil
    guard let client = CloudAutomationConfiguration.connectors() else { return }
    working = true
    defer { working = false }
    do {
      _ = try await client.revoke(connector.id)
      await refresh()
    } catch {
      message = "connector.error"
    }
  }

  static let localCatalog: [ConnectorLink] = [
    .init(id: "google-drive", kind: "google", status: .unavailable, scopes: ["drive.readonly"]),
    .init(
      id: "google-calendar", kind: "google", status: .unavailable, scopes: ["calendar.readonly"]),
    .init(id: "context7", kind: "mcp", status: .unavailable, scopes: ["docs.read"]),
  ]
}

enum ConnectorWebAuthorizationResult {
  case callback(URL)
  case cancelled
  case failed
}

@MainActor
private final class ConnectorWebAuthorization: NSObject,
  ASWebAuthenticationPresentationContextProviding
{
  private var session: ASWebAuthenticationSession?

  func authorize(url: URL, callbackScheme: String) async -> ConnectorWebAuthorizationResult {
    await withCheckedContinuation { continuation in
      let session = ASWebAuthenticationSession(
        url: url, callbackURLScheme: callbackScheme
      ) { [weak self] callbackURL, error in
        Task { @MainActor in
          self?.session = nil
          if let callbackURL {
            continuation.resume(returning: .callback(callbackURL))
          } else if let error = error as? ASWebAuthenticationSessionError,
            error.code == .canceledLogin
          {
            continuation.resume(returning: .cancelled)
          } else {
            continuation.resume(returning: .failed)
          }
        }
      }
      session.presentationContextProvider = self
      session.prefersEphemeralWebBrowserSession = false
      self.session = session
      if !session.start() {
        self.session = nil
        continuation.resume(returning: .failed)
      }
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first { $0.isKeyWindow } ?? ASPresentationAnchor()
  }
}

struct ChatFileAttachment: Equatable {
  let name: String
  let byteCount: Int
}
