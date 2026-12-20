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
  @State private var phase: Phase = .consent

  private enum Phase: Equatable {
    case consent
    case running
    case failed
  }

  private var request: CloudAutomationRequest {
    CloudAutomationRequest(
      input: input,
      consent: .init(provider: CloudAutomationConfiguration.provider, approved: true)
    )
  }

  var body: some View {
    NavigationStack {
      Group {
        switch phase {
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
    .onDisappear { task?.cancel() }
  }

  private var consentForm: some View {
    Form {
      Section("automation.cloud.provider") {
        Text(verbatim: "SubQ")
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
          start()
        }
        .accessibilityIdentifier("automation.cloud.send")
      }
    }
  }

  private var payload: String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let data = try? encoder.encode(request) else { return "" }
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
          start()
        }
      default:
        ProgressView("automation.cloud.waiting")
      }
      Spacer(minLength: 0)
      Button("automation.cloud.stop", role: .destructive) {
        task?.cancel()
        intake?.reset()
        phase = .consent
        PrototypeHaptics.warning()
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func start() {
    guard let intake = CloudAutomationConfiguration.intake() else {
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
