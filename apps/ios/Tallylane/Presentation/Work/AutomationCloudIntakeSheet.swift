import SwiftUI

/// Reviews the outgoing payload, then streams a Cloud Automation draft.
struct AutomationCloudIntakeSheet: View {
  let input: CloudAutomationInput
  let revisionID: String?
  let onQuestion: (String) -> Void
  let onDraft: (_ title: String, _ instructions: String, _ revisionID: String?) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var intake: AutomationCloudIntake?
  @State private var task: Task<Void, Never>?
  @State private var phase: Phase = .loading
  @State private var provider: CloudAutomationProvider?
  @State private var previous: CloudAutomationProvider?

  private enum Phase: Equatable {
    case loading
    case consent
    case running
    case failed
  }

  private var request: CloudAutomationRequest? {
    provider.map {
      CloudAutomationRequest(
        input: input, consent: .init(provider: $0, approved: !providerChanged))
    }
  }

  private var providerChanged: Bool { provider?.replaces(previous) ?? false }

  var body: some View {
    NavigationStack {
      Group {
        switch phase {
        case .loading: ProgressView("automation.cloud.waiting")
        case .consent: consentForm
        case .running, .failed: progress
        }
      }
      .navigationTitle("automation.cloud.title")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.cancel") { dismiss() }
        }
      }
    }
    .task { await loadProvider() }
    .onDisappear { task?.cancel() }
  }

  private var consentForm: some View {
    Form {
      Section("automation.cloud.provider") {
        if let provider {
          Text(verbatim: provider.name)
            .accessibilityIdentifier("automation.cloud.provider.name")
          if provider.host != provider.name {
            Text(verbatim: provider.host).foregroundStyle(.secondary)
          }
        }
      }
      if providerChanged, let previous {
        Section {
          Label("automation.cloud.providerChanged", systemImage: "exclamationmark.triangle")
          LabeledContent("automation.cloud.providerPrevious") {
            Text(verbatim: "\(previous.name) (\(previous.host))")
          }
          Button("automation.cloud.providerApprove") {
            PrototypeHaptics.impact()
            provider?.approve()
            self.previous = provider
          }
          .accessibilityIdentifier("automation.cloud.provider.approve")
        }
      }
      Section {
        Text(verbatim: payload)
          .font(.footnote.monospaced())
          .textSelection(.enabled)
          .accessibilityIdentifier("automation.cloud.payload")
      } header: {
        Text("automation.cloud.sent")
      }
      Section("automation.cloud.onlySelected") {
        Text("automation.cloud.disclosure")
        NavigationLink("automation.cloud.policy") { PrivacyNoticeView() }
      }
      Section {
        Button("automation.cloud.send") {
          PrototypeHaptics.impact()
          provider?.approve()
          start()
        }
        .disabled(providerChanged)
        .accessibilityIdentifier("automation.cloud.send")
      }
    }
  }

  private var payload: String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let request, let data = try? encoder.encode(request) else { return "" }
    return String(data: data, encoding: .utf8) ?? ""
  }

  @ViewBuilder private var progress: some View {
    VStack(alignment: .leading, spacing: 16) {
      switch intake?.state {
      case .streaming(let preview):
        Text(verbatim: preview.displayText)
          .accessibilityIdentifier("automation.cloud.preview")
        ProgressView()
      case .failed:
        Label("automation.cloud.failed", systemImage: "exclamationmark.triangle")
        Button("automation.cloud.retry") {
          PrototypeHaptics.impact()
          // The provider may be the reason for the failure, so disclose it again.
          phase = .loading
          Task { await loadProvider() }
        }
      default:
        if phase == .failed {
          Label("automation.cloud.failed", systemImage: "exclamationmark.triangle")
          Button("automation.cloud.retry") {
            PrototypeHaptics.impact()
            phase = .loading
            Task { await loadProvider() }
          }
        } else {
          ProgressView("automation.cloud.waiting")
        }
      }
      Spacer(minLength: 0)
      Button("automation.cloud.stop", role: .destructive) {
        task?.cancel()
        intake?.reset()
        // Without a disclosed provider there is nothing to consent to.
        if provider == nil { dismiss() } else { phase = .consent }
        PrototypeHaptics.warning()
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func loadProvider() async {
    do {
      provider = try await CloudAutomationConfiguration.provider()
      previous = CloudAutomationProvider.approved()
      intake = nil
      phase = .consent
    } catch {
      phase = .failed
    }
  }

  private func start() {
    guard let request, let intake = CloudAutomationConfiguration.intake() else {
      phase = .failed
      PrototypeHaptics.error()
      return
    }
    self.intake = intake
    phase = .running
    task = Task {
      await intake.submit(request)
      guard !Task.isCancelled else { return }
      switch intake.state {
      case .completed(.question(let question)):
        onQuestion(question)
      case .completed(.draft(let title, let instructions)):
        onDraft(title, instructions, revisionID)
      case .failed:
        phase = .failed
        PrototypeHaptics.error()
      case .idle, .sending, .streaming:
        break
      }
      if case .completed = intake.state {
        PrototypeHaptics.success()
        dismiss()
      }
    }
  }
}
