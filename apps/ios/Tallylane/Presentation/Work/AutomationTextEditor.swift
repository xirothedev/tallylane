import SwiftUI

struct AutomationTextEditor: View {
  @Environment(\.dismiss) private var dismiss
  @State var title: String
  @State var instructions: String
  let save: (String, String) -> Bool
  @State private var saveFailed = false

  var body: some View {
    NavigationStack {
      Form {
        Section("automation.manual.title") {
          TextField("automation.manual.title", text: $title)
            .accessibilityIdentifier("automation.manual.title")
        }
        Section("automation.manual.instructions") {
          TextField("automation.manual.instructions", text: $instructions, axis: .vertical)
            .lineLimit(4...10)
            .accessibilityIdentifier("automation.manual.instructions")
        }
      }
      .navigationTitle("automation.manual.heading")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("action.save") {
            if save(title, instructions) {
              PrototypeHaptics.success()
              dismiss()
            } else {
              PrototypeHaptics.error()
              saveFailed = true
            }
          }
          .disabled(
            !(1...160).contains(title.trimmingCharacters(in: .whitespacesAndNewlines).count)
              || !(1...2_000).contains(
                instructions.trimmingCharacters(in: .whitespacesAndNewlines).count)
          )
          .accessibilityIdentifier("automation.manual.save")
        }
      }
      .alert("automation.manual.failed", isPresented: $saveFailed) {
        Button("action.done", role: .cancel) {}
      }
    }
  }
}
