import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SepaySettingsView: View {
  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(SepayAccountModel.self) private var model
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
            .foregroundStyle(PrototypeTheme.secondaryText)
        }
        if model.isLoading {
          ServerLoadingRow()
        }
        if let lastError = model.lastError, lastError != .notConfigured {
          ServerErrorBanner(title: LocalizedStringKey(lastError.messageKey))
        }
        if model.isShowingStaleCache {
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
            if model.lastError == nil, model.credentials != nil {
              label = ""
              ServerActionFeedback.success(locale.appString("sepay.created"))
            } else if model.lastError != nil, model.lastError != .notConfigured {
              ServerActionFeedback.failure()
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
            .foregroundStyle(PrototypeTheme.secondaryText)
          LabeledContent("sepay.webhookUrl") {
            Text(verbatim: credentials.webhookURL.absoluteString)
              .font(.footnote.monospaced())
              .textSelection(.enabled)
              .multilineTextAlignment(.trailing)
          }
          Button(copiedField == "url" ? "sepay.copied" : "sepay.copyWebhook") {
            copySecret(credentials.webhookURL.absoluteString)
            copiedField = "url"
            ServerActionFeedback.success(locale.appString("sepay.copied"))
          }
          .accessibilityIdentifier("sepay.copy.webhook")
          LabeledContent("sepay.apiKey") {
            Text(verbatim: credentials.apiKey)
              .font(.footnote.monospaced())
              .textSelection(.enabled)
              .multilineTextAlignment(.trailing)
          }
          Button(copiedField == "key" ? "sepay.copied" : "sepay.copyApiKey") {
            copySecret(credentials.apiKey)
            copiedField = "key"
            ServerActionFeedback.success(locale.appString("sepay.copied"))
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
            VStack(alignment: .leading, spacing: Metrics.gap) {
              CompactRow(
                symbol: "building.columns", symbolColor: PrototypeTheme.secondaryText
              ) {
                VStack(alignment: .leading, spacing: Metrics.gapTight) {
                  if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Metrics.gapTight) {
                      Text(verbatim: connection.label)
                        .font(.body.weight(.semibold))
                      connectionStatus(connection)
                    }
                  } else {
                    HStack(alignment: .firstTextBaseline) {
                      Text(verbatim: connection.label)
                        .font(.body.weight(.semibold))
                      Spacer()
                      connectionStatus(connection)
                    }
                  }
                  if let last = connection.lastWebhookAt {
                    LabeledContent("sepay.lastWebhook") {
                      Text(last, format: .dateTime.day().month(.abbreviated).hour().minute())
                    }
                    .font(.footnote)
                    .foregroundStyle(PrototypeTheme.secondaryText)
                  }
                }
              }
              if connection.status == .active {
                let actionLayout =
                  dynamicTypeSize.isAccessibilitySize
                  ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.gap))
                  : AnyLayout(HStackLayout(alignment: .center, spacing: Metrics.gapSection))
                actionLayout {
                  Button("sepay.rotate") {
                    Task {
                      await model.rotateConnection(id: connection.id)
                      if model.lastError == nil,
                        model.credentials?.connection.id == connection.id
                      {
                        ServerActionFeedback.success(locale.appString("sepay.rotated"))
                      } else if model.lastError != nil, model.lastError != .notConfigured {
                        ServerActionFeedback.failure()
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
                .font(.subheadline.weight(.medium))
                .padding(.bottom, Metrics.gapRow)
              }
            }
            .modifier(GroupedRowInsets())
            .accessibilityIdentifier("sepay.connection.\(connection.id)")
          }
        } header: {
          Text("sepay.connections")
        } footer: {
          Text("sepay.networkRequired")
        }
      }
    }
    .groupedListStyle()
    .modifier(CompactDockClearance())
    .navigationTitle("settings.sepay.title")
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("sepay.content")
    .task {
      model.loadCache()
      await model.refreshConnections()
    }
    .refreshable { await model.refreshConnections() }
    // The one-time key is kept only while this screen shows it.
    .onDisappear { model.clearCredentials() }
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
            ServerActionFeedback.success(locale.appString("sepay.revoked"))
          } else if model.lastError != .notConfigured {
            ServerActionFeedback.failure()
          }
        }
      }
      .accessibilityIdentifier("sepay.revoke.confirm")
      Button("action.cancel", role: .cancel) {
        revokeID = nil
      }
    }
  }

  /// Keeps a one-time secret on this device and off the clipboard after ten minutes.
  private func copySecret(_ value: String) {
    UIPasteboard.general.setItems(
      [[UTType.utf8PlainText.identifier: value]],
      options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: 600)])
  }

  @ViewBuilder
  private func connectionStatus(_ connection: SepayConnection) -> some View {
    Text(
      LocalizedStringKey(
        connection.status == .active ? "sepay.status.active" : "sepay.status.revoked")
    )
    .font(.footnote.weight(.medium))
    .foregroundStyle(
      connection.status == .active ? PrototypeTheme.success : PrototypeTheme.secondaryText)
  }
}
