import SwiftUI
import UIKit

struct SepaySettingsView: View {
  @Environment(\.locale) private var locale
  @State private var model = SepayAccountModel.live()
  @State private var label = ""
  @State private var revokeID: UUID?
  @State private var copiedField: String?

  private var confirmingRevoke: Binding<Bool> {
    Binding(
      get: { revokeID != nil },
      set: { if !$0 { revokeID = nil } }
    )
  }

  var body: some View {
    Form {
      Section {
        if !model.isConfigured && model.connections.isEmpty {
          Text("sepay.notConfigured")
            .foregroundStyle(.secondary)
        }
        if model.isLoading {
          ServerLoadingRow()
        }
        if let lastError = model.lastError, lastError != .notConfigured {
          ServerErrorBanner(messageKey: lastError.messageKey)
        }
        if model.usingCachedData {
          ServerCachedBanner(title: "transactions.server.cached")
        }
        TextField("sepay.label", text: $label)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .accessibilityIdentifier("sepay.label")
        Button("sepay.create") {
          let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
          Task {
            await model.createConnection(label: trimmed.isEmpty ? nil : trimmed)
            if model.credentials != nil {
              label = ""
              PrototypeHaptics.success()
              AccessibilityNotification.Announcement(locale.appString("sepay.created")).post()
            } else if model.lastError != nil, model.lastError != .notConfigured {
              PrototypeHaptics.error()
            }
          }
        }
        .disabled(!model.isConfigured || model.isLoading)
        .accessibilityIdentifier("sepay.create")
      } header: {
        Text("sepay.connections")
      } footer: {
        Text("sepay.networkRequired")
      }

      if let credentials = model.credentials {
        Section {
          Text("sepay.credentials.once")
            .font(.footnote)
            .foregroundStyle(.secondary)
          LabeledContent("sepay.webhookUrl") {
            Text(verbatim: credentials.webhookURL.absoluteString)
              .font(.footnote.monospaced())
              .textSelection(.enabled)
              .multilineTextAlignment(.trailing)
          }
          Button(copiedField == "url" ? "sepay.copied" : "sepay.copyWebhook") {
            UIPasteboard.general.string = credentials.webhookURL.absoluteString
            copiedField = "url"
            PrototypeHaptics.success()
            AccessibilityNotification.Announcement(locale.appString("sepay.copied")).post()
          }
          .accessibilityIdentifier("sepay.copy.webhook")
          LabeledContent("sepay.apiKey") {
            Text(verbatim: credentials.apiKey)
              .font(.footnote.monospaced())
              .textSelection(.enabled)
              .multilineTextAlignment(.trailing)
          }
          Button(copiedField == "key" ? "sepay.copied" : "sepay.copyApiKey") {
            UIPasteboard.general.string = credentials.apiKey
            copiedField = "key"
            PrototypeHaptics.success()
            AccessibilityNotification.Announcement(locale.appString("sepay.copied")).post()
          }
          .accessibilityIdentifier("sepay.copy.key")
          Button("sepay.hideCredentials", role: .cancel) {
            copiedField = nil
            model.clearCredentials()
          }
        } header: {
          Text("sepay.credentials")
        }
      }

      if let status = model.bankHubStatus {
        Section {
          LabeledContent("bankHub.title") {
            Text(
              LocalizedStringKey(
                status.reason == .contractTermsCoverageUnverified
                  ? "bankHub.unverified" : "bankHub.disabled")
            )
          }
          .accessibilityIdentifier("bankHub.status")
        } header: {
          Text("bankHub.title")
        } footer: {
          Text("bankHub.body")
        }
      }

      if !model.connections.isEmpty {
        Section {
          ForEach(model.connections) { connection in
            VStack(alignment: .leading, spacing: 6) {
              CompactRow(
                symbol: "building.columns", symbolColor: PrototypeTheme.secondaryText
              ) {
                VStack(alignment: .leading, spacing: 4) {
                  HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: connection.label)
                      .font(.body.weight(.semibold))
                    Spacer()
                    Text(
                      LocalizedStringKey(
                        connection.status == .active
                          ? "sepay.status.active" : "sepay.status.revoked")
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(
                      connection.status == .active ? PrototypeTheme.success : .secondary)
                  }
                  if let last = connection.lastWebhookAt {
                    LabeledContent("sepay.lastWebhook") {
                      Text(last, format: .dateTime.day().month(.abbreviated).hour().minute())
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                  }
                }
              }
              if connection.status == .active {
                HStack(spacing: 16) {
                  Button("sepay.rotate") {
                    Task {
                      await model.rotateConnection(id: connection.id)
                      if model.credentials?.connection.id == connection.id {
                        PrototypeHaptics.success()
                        AccessibilityNotification.Announcement(locale.appString("sepay.rotated"))
                          .post()
                      } else if model.lastError != nil, model.lastError != .notConfigured {
                        PrototypeHaptics.error()
                      }
                    }
                  }
                  .disabled(!model.isConfigured || model.isLoading)
                  .accessibilityIdentifier("sepay.rotate.\(connection.id)")

                  Button("sepay.revoke", role: .destructive) {
                    revokeID = connection.id
                  }
                  .disabled(!model.isConfigured || model.isLoading)
                  .accessibilityIdentifier("sepay.revoke.\(connection.id)")
                }
                .buttonStyle(.borderless)
                .font(.footnote.weight(.medium))
              }
            }
            .padding(.vertical, 2)
            .accessibilityIdentifier("sepay.connection.\(connection.id)")
          }
        } header: {
          Text("sepay.connections")
        } footer: {
          Text("sepay.networkRequired")
        }
      }
    }
    .modifier(CompactDockClearance())
    .navigationTitle("settings.sepay.title")
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("sepay.content")
    .task {
      model.loadCache()
      await model.refresh()
    }
    .refreshable { await model.refresh() }
    .confirmationDialog(
      "sepay.revoke.confirm",
      isPresented: confirmingRevoke,
      titleVisibility: .visible
    ) {
      Button("sepay.revoke", role: .destructive) {
        guard let revokeID else { return }
        self.revokeID = nil
        Task {
          await model.revokeConnection(id: revokeID)
          if model.lastError == nil {
            PrototypeHaptics.success()
            AccessibilityNotification.Announcement(locale.appString("sepay.revoked")).post()
          } else if model.lastError != .notConfigured {
            PrototypeHaptics.error()
          }
        }
      }
      .accessibilityIdentifier("sepay.revoke.confirm")
      Button("action.cancel", role: .cancel) {
        revokeID = nil
      }
    }
  }
}
