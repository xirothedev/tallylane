import SwiftUI
import UniformTypeIdentifiers

struct CloudAISettingsView: View {
  @AppStorage("automation.localModel") private var localModel = LocalAutomationModel.apple.rawValue
  @AppStorage("cloudAutomation.permission") private var cloudPermission = false
  @AppStorage(CloudAutomationConfiguration.baseURLKey) private var baseURL = ""
  @State private var appleAvailable = false
  @State private var importingModel = false
  @State private var importedModel: ImportedModel?
  @State private var importFailed = false
  @State private var removeFailed = false
  private let modelStore = ImportedModelStore()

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
      localSection
      permissionSection
      connectionSection
      weightsSection
    }
    .groupedListStyle()
    .modifier(CompactDockClearance())
    .navigationTitle("settings.cloud.title")
    .fileImporter(
      isPresented: $importingModel, allowedContentTypes: [.data], onCompletion: importModel
    )
    .alert("settings.cloud.weights.failed", isPresented: $importFailed) {
      Button("action.done", role: .cancel) {}
    }
    .alert("settings.cloud.weights.failed", isPresented: $removeFailed) {
      Button("action.done", role: .cancel) {}
    }
    .onAppear {
      appleAvailable = AutomationIntake.isAvailable(in: .current)
      importedModel = modelStore.current()
    }
  }

  private var localSection: some View {
    Section {
      LabeledContent("settings.cloud.apple") {
        Text(appleAvailable ? "settings.cloud.apple.available" : "settings.cloud.apple.unavailable")
      }
      Picker("settings.cloud.model", selection: $localModel) {
        ForEach(LocalAutomationModel.allCases, id: \.rawValue) { model in
          Text(model.title).tag(model.rawValue)
        }
      }
      .sensoryFeedback(.selection, trigger: localModel)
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
  }

  private var permissionSection: some View {
    Section {
      Toggle("settings.cloud.permission", isOn: $cloudPermission)
        .sensoryFeedback(.selection, trigger: cloudPermission)
        .accessibilityIdentifier("settings.cloud.permission")
    } footer: {
      Text("settings.cloud.permission.footer")
    }
  }

  private var connectionSection: some View {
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

  private var weightsSection: some View {
    Section {
      if let importedModel {
        LabeledContent("settings.cloud.weights.imported") {
          Text(verbatim: weightsDetail(importedModel))
        }
        Button("settings.cloud.weights.remove", role: .destructive) {
          do {
            try modelStore.remove()
            self.importedModel = nil
            PrototypeHaptics.warning()
          } catch {
            PrototypeHaptics.error()
            removeFailed = true
          }
        }
      } else {
        Button("settings.cloud.weights.import") { importingModel = true }
      }
    } header: {
      Text("settings.cloud.weights")
    } footer: {
      Text("settings.cloud.weights.footer")
    }
  }

  private func weightsDetail(_ model: ImportedModel) -> String {
    let size = ByteCountFormatter.string(fromByteCount: Int64(model.byteCount), countStyle: .file)
    return "\(model.name) · \(size)"
  }

  private func importModel(_ result: Result<URL, any Error>) {
    guard case .success(let url) = result else { return }
    Task {
      do {
        importedModel = try await Task.detached {
          try modelStore.importModel(from: url)
        }.value
        PrototypeHaptics.success()
      } catch {
        PrototypeHaptics.error()
        importFailed = true
      }
    }
  }
}
