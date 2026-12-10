import SwiftUI
import TallylanePrototype

struct AskQuestionCard: View {
  let flow: AskQuestionFlow
  let automationID: String?
  @Binding var hasMarkedText: Bool
  @Environment(PrototypeStore.self) private var store
  @FocusState private var focused: Bool
  @State private var resetToken = UUID()

  private var customAnswer: Binding<String> {
    Binding(
      get: { store.questions(forAutomation: automationID)?.customAnswer ?? "" },
      set: { store.setQuestionCustomAnswer($0, automationID: automationID) }
    )
  }

  private var markedText: Binding<Bool> {
    Binding(
      get: { hasMarkedText },
      set: {
        hasMarkedText = $0
        store.setChatCompositionActive($0)
      }
    )
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Button("chat.questions.previous", systemImage: "chevron.left") {
          if store.previousQuestion(automationID: automationID) { resetToken = UUID() }
        }
        .disabled(hasMarkedText || flow.position == 1)
        .accessibilityIdentifier("chat.questions.previous")
        Text("\(flow.position) / \(flow.questionCount)")
          .font(.subheadline)
          .foregroundStyle(.secondary)
        Button("chat.questions.next", systemImage: "chevron.right") {
          if store.nextQuestion(automationID: automationID) { resetToken = UUID() }
        }
        .disabled(hasMarkedText || flow.position == flow.questionCount)
        .accessibilityIdentifier("chat.questions.next")
        Spacer()
        Button("action.close", systemImage: "xmark") {
          _ = store.closeQuestions(automationID: automationID)
        }
        .disabled(hasMarkedText)
        .accessibilityIdentifier("chat.questions.close")
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.plain)
      .frame(minHeight: 44)

      Text(verbatim: flow.currentQuestion.prompt)
        .font(.title3.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)

      ForEach(flow.currentQuestion.options.indices, id: \.self) { index in
        let option = flow.currentQuestion.options[index]
        let selected = flow.selectedOptionIDs.contains(option.id)
        Button {
          let selected = store.selectQuestionOption(option.id, automationID: automationID)
          // Single choice clears the custom answer, so the composer must show that.
          if selected, flow.currentQuestion.mode == .single { resetToken = UUID() }
        } label: {
          HStack(alignment: .top, spacing: 12) {
            Text("\(index + 1)")
              .font(.subheadline.weight(.medium))
              .frame(width: 32, height: 32)
              .background(PrototypeTheme.raised, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
              Text(verbatim: option.label).foregroundStyle(.primary)
              Text(verbatim: option.note).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
          }
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(hasMarkedText)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("chat.questions.option.\(option.id)")
        Divider()
      }

      HStack(alignment: .bottom, spacing: 12) {
        Image(systemName: "pencil").foregroundStyle(.secondary).accessibilityHidden(true)
        #if canImport(UIKit)
          ChatComposerTextView(
            text: customAnswer, prompt: String(localized: "chat.questions.custom"),
            isFocused: $focused, onSubmit: submit, resetToken: resetToken,
            hasMarkedText: markedText, identifier: "chat.questions.custom"
          )
          .frame(minHeight: 44, maxHeight: 96)
        #else
          TextField("chat.questions.custom", text: customAnswer, axis: .vertical)
            .focused($focused)
            .onSubmit(submit)
            .accessibilityIdentifier("chat.questions.custom")
        #endif
        Button("chat.send", systemImage: "arrow.up") { submit() }
          .labelStyle(.iconOnly)
          .buttonStyle(.borderedProminent)
          .frame(minWidth: 44, minHeight: 44)
          .disabled(hasMarkedText || flow.submit() == nil)
          .accessibilityIdentifier("chat.questions.send")
      }
    }
    .padding(18)
    .frame(maxWidth: 660)
    .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 24))
    .overlay(RoundedRectangle(cornerRadius: 24).stroke(PrototypeTheme.separator))
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
    .frame(maxWidth: .infinity)
  }

  private func submit() {
    guard !hasMarkedText else { return }
    if store.submitQuestions(automationID: automationID) {
      focused = false
      resetToken = UUID()
    }
  }
}
