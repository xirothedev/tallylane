import SwiftUI

struct CloudAISettingsView: View {
  @AppStorage("automation.localModel") private var localModel = LocalAutomationModel.apple.rawValue
  @AppStorage("cloudAutomation.permission") private var cloudPermission = false
  @AppStorage(CloudAutomationConfiguration.baseURLKey) private var baseURL = ""
  @State private var appleAvailable = false

  private enum LocalAutomationModel: String, CaseIterable {
    case apple, qwen, manual

    var title: LocalizedStringKey {
      switch self {
      case .apple: "settings.cloud.model.apple"
      case .qwen: "settings.cloud.model.qwen"
      case .manual: "settings.cloud.model.manual"
      }
    }
  }

  var body: some View {
    Form {
      Section {
        LabeledContent("settings.cloud.apple") {
          Text(
            appleAvailable
              ? "settings.cloud.apple.available" : "settings.cloud.apple.unavailable"
          )
        }
        Picker("settings.cloud.model", selection: $localModel) {
          ForEach(LocalAutomationModel.allCases, id: \.rawValue) { model in
            Text(model.title).tag(model.rawValue)
          }
        }
        .accessibilityIdentifier("settings.cloud.model")
        if localModel == LocalAutomationModel.qwen.rawValue {
          Text("settings.cloud.model.qwenUnavailable")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      } header: {
        Text("settings.cloud.local")
      } footer: {
        Text("settings.cloud.local.footer")
      }

      Section {
        Toggle("settings.cloud.permission", isOn: $cloudPermission)
          .accessibilityIdentifier("settings.cloud.permission")
      } footer: {
        Text("settings.cloud.permission.footer")
      }

      Section {
        LabeledContent("settings.cloud.status") {
          Text(
            CloudAutomationConfiguration.isConfigured
              ? "settings.cloud.status.configured" : "settings.cloud.status.notConfigured"
          )
        }
        #if DEBUG
          TextField("settings.cloud.endpoint", text: $baseURL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.URL)
            .accessibilityIdentifier("settings.cloud.endpoint")
        #endif
      } header: {
        Text("settings.cloud.connection")
      } footer: {
        Text("settings.cloud.endpoint.footer")
      }
    }
    .navigationTitle("settings.cloud.title")
    .onAppear { appleAvailable = AutomationIntake.isAvailable(in: .current) }
  }
}
